// SPDX-License-Identifier: GPL-3.0-or-later
// Freestanding Windows callbacks for rime_api.ahk. Regenerate with tools/build_callbacks.py.
// Each entry point must fit in its own relocation-free section.
typedef __UINTPTR_TYPE__ Word;
typedef unsigned int UInt;
typedef struct Event Event;
struct Event {
    Event *next;
    Word size, kind, generation, id, line;
    char *first, *second;
    char strings[];
};

// The first fields are supplied by RimeCallbackBridge in this order, one pointer per field.
typedef struct {
    UInt (__stdcall *thread_id)(void);
    void *(__stdcall *alloc)(void *, UInt, Word);
    int (__stdcall *free)(void *, UInt, void *);
    void (__stdcall *lock)(void *);
    void (__stdcall *unlock)(void *);
    int (__stdcall *post)(void *, UInt, Word, Word);
    void (__cdecl *dispatch)(Word, Word, const char *, const char *, Word);
    void *heap, *window;
    Word message, owner;
    // Zero-initialized native state. Never hold the SRW lock across an AHK call.
    void *mutex;
    Word generation[2], bytes, posted;
    Event *head, *tail;
    Word count;
} Bridge;

_Static_assert(sizeof(Bridge) == 19 * sizeof(Word), "Update the AHK state layout");
_Static_assert(sizeof(Event) == 8 * sizeof(Word), "Update the AHK event layout");

#define INLINE static inline __attribute__((always_inline))
#define ENTRY(result, name) __attribute__((section("." #name))) result __cdecl name
#define LIMIT (16u * 1024 * 1024)
// Keep the last 64 KiB available for notifications even during a burst of logs.
#define LOG_LIMIT (LIMIT - 64u * 1024)

INLINE Word length(const char *s) {
    Word n = 0;
    if (s) {
        while (s[n++]) {}
    }
    return n;
}

INLINE char *copy(char *dest, const char *src, Word n) {
    for (Word i = 0; i < n; ++i)
        dest[i] = src[i];
    return src ? dest : 0;
}

INLINE void deliver(Bridge *b, Word kind, Word id, const char *first, const char *second, Word line) {
    if (b->thread_id() == b->owner) {
        b->dispatch(kind, id, first, second, line);
        return;
    }

    // Both UTF-8 pointers expire on return. Capture the generation and strings under one lock.
    // Drop new records when full rather than blocking a worker that the owner may be joining.
    b->lock(&b->mutex);
    Word a = length(first), c = length(second);
    Word size = sizeof(Event) + a + c;
    Word limit = kind == 0 ? LIMIT : LOG_LIMIT;
    if (b->generation[kind] && a <= limit && c <= limit && b->bytes + size <= limit) {
        Event *e = b->alloc(b->heap, 0, size);
        if (e) {
            e->next = 0;
            e->size = size;
            e->kind = kind;
            e->generation = b->generation[kind];
            e->id = id;
            e->line = line;
            e->first = copy(e->strings, first, a);
            e->second = copy(e->strings + a, second, c);
            if (b->tail)
                b->tail->next = e;
            else
                b->head = e;
            b->tail = e;
            b->bytes += size;
            ++b->count;
            // The message only wakes the owner. No pointer is accepted from a window message.
            if (!b->posted)
                b->posted = b->post(b->window, (UInt)b->message, 0, 0);
        }
    }
    b->unlock(&b->mutex);
}

ENTRY(void, notify)(Bridge *b, Word session, const char *type, const char *value) {
    deliver(b, 0, session, type, value, 0);
}

ENTRY(void, logmsg)(Bridge *b, UInt level, const char *file, UInt line, const char *message) {
    deliver(b, 1, level, file, message, line);
}

ENTRY(void, change)(Bridge *b, Word kind, Word generation) {
    b->lock(&b->mutex);
    b->generation[kind] = generation;
    b->unlock(&b->mutex);
}

// The script is the only consumer. A count taken under the lock bounds one
// FIFO snapshot even if another producer keeps appending while handlers run.
ENTRY(Word, count)(Bridge *b) {
    b->lock(&b->mutex);
    Word result = b->count;
    b->unlock(&b->mutex);
    return result;
}

// Even discarded records consume part of the batch. AHK owns each returned
// record until it calls release after the handler finishes.
ENTRY(Event *, pop)(Bridge *b, Word *remaining) {
    while (*remaining) {
        b->lock(&b->mutex);
        Event *e = b->head;
        if (!e) {
            b->unlock(&b->mutex);
            return 0;
        }
        b->head = e->next;
        if (!b->head) {
            b->tail = 0;
            b->posted = 0;
        }
        --b->count;
        --*remaining;
        b->bytes -= e->size;
        int current = e->generation == b->generation[e->kind];
        b->unlock(&b->mutex);
        if (current)
            return e;
        b->free(b->heap, 0, e);
    }
    return 0;
}

ENTRY(void, release)(Bridge *b, Event *e) {
    b->free(b->heap, 0, e);
}
