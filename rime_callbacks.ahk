; SPDX-License-Identifier: GPL-3.0-or-later

; One bridge per process. Only the owner thread ever enters AutoHotkey. The native entry points
; and their state outlive individual registrations because librime can retain an in-flight log sink.
; Worker events share a 16 MiB FIFO. New events are dropped on overflow. A wake message, join or
; finalize drains the queue, ignoring records belonging to handlers that have since been replaced.
class RimeCallbackBridge {
    static NOTIFY := 0
    static LOG := 1
    static slots := [0, 0]
    static state := 0
    static generation := 0
    static depth := 0

    static Set(api, kind, handler, context, raw := false) {
        local logging := kind == this.LOG
        if logging && !api.api_available("set_log_handler") {
            return false
        }
        if this.depth {
            throw RimeError("Cannot change handlers during a callback.")
        }

        ; Timers and the wake message must see the script slot and its native generation change together.
        local prior := Critical("On")
        try {
            local previous := this.slots[kind + 1], next := 0
            local was_managed := previous && !previous.raw
            local managed := !raw && handler !== 0
            local ptr, offset
            if managed {
                if !HasMethod(handler, "Call", logging ? 5 : 4) {
                    throw TypeError("Invalid callback signature.")
                }
                ptr := IsObject(context) ? context.Ptr : context
                if !(ptr is Integer) {
                    throw TypeError("Expected a pointer or buffer for callback data.")
                }
                next := {raw: false, handler: handler, context: context, ptr: ptr}
                if !this.state {
                    this.Init()
                }
                handler := this.base_address + (logging ? this.code.logmsg : this.code.notify)
                context := this.state
            } else if handler {
                next := {raw: true}
            }

            ; Replacing a managed handler leaves the native entry point alone. librime does not
            ; synchronize writes to the notification handler with a running deployment worker.
            if !managed || !was_managed {
                if !logging && api.is_maintenance_mode() {
                    throw Error("Join the maintenance thread before changing the native notification handler.")
                }
                offset := logging ? RimeApi.set_log_handler_offset : RimeApi.set_notification_handler_offset
                DllCall(api.fp(offset), "Ptr", handler, "Ptr", context, "CDecl")
            }

            this.slots[kind + 1] := next
            if managed || was_managed {
                DllCall(this.base_address + this.code.change, "Ptr", this.state,
                    "UPtr", kind, "UPtr", managed ? ++this.generation : 0, "CDecl")
                local other := this.slots[2 - kind]
                if managed != was_managed && (!other || other.raw) {
                    OnMessage(this.message, this.wake, managed ? 1 : 0)
                    if !managed {
                        this.Drain()
                    }
                }
            }
            return true
        } catch Error as err {
            throw RimeError("Failed to set Rime handler: " . err.Message)
        } finally {
            Critical(prior)
        }
    }

    static Dispatch(kind, id, first, second, line) {
        local slot := this.slots[kind + 1]
        if !slot || slot.raw {
            return
        }
        this.depth += 1
        try {
            if kind == this.LOG {
                slot.handler.Call(slot.ptr, id, first, line, second)
            } else {
                slot.handler.Call(slot.ptr, id, first, second)
            }
        } finally {
            this.depth -= 1
        }
    }

    static Drain(*) {
        if this.state {
            DllCall(this.base_address + this.code.drain, "Ptr", this.state, "CDecl")
        }
    }

    static Init() {
        local code := this.CodeBytes(), size := StrLen(code.data), old := 0
        local base_address := DllCall("VirtualAlloc", "Ptr", 0, "UPtr", size, "UInt", 0x3000, "UInt", 4, "Ptr")
        if !base_address {
            throw OSError()
        }
        try {
            if !DllCall("Crypt32\CryptStringToBinaryW", "Str", code.data, "UInt", 0, "UInt", 1,
                "Ptr", base_address, "UInt*", &size, "Ptr", 0, "Ptr", 0)
                || !DllCall("VirtualProtect", "Ptr", base_address, "UPtr", size, "UInt", 0x20, "UInt*", &old)
                || !DllCall("FlushInstructionCache", "Ptr", -1, "Ptr", base_address, "UPtr", size) {
                throw OSError()
            }
            this.message := DllCall("RegisterWindowMessageW", "Str", "librime-ahk.callbacks", "UInt")
            if !this.message {
                throw OSError()
            }
            this.wake := this.Drain.Bind(this)
            ; Match Bridge in tools/callbacks.c. The last seven words are native queue state.
            local state := Buffer(18 * A_PtrSize, 0)
            local name, addr, module
            for name in ["GetCurrentThreadId", "HeapAlloc", "HeapFree", "AcquireSRWLockExclusive",
                "ReleaseSRWLockExclusive", "PostMessageW"] {
                module := DllCall("GetModuleHandleW", "Str", name == "PostMessageW" ? "user32" : "kernel32", "Ptr")
                addr := DllCall("GetProcAddress", "Ptr", module, "AStr", name, "Ptr")
                if !addr {
                    throw OSError()
                }
                NumPut("Ptr", addr, state, (A_Index - 1) * A_PtrSize)
            }
            NumPut("Ptr", CallbackCreate(this.Dispatch.Bind(this), "C", 5),
                "Ptr", DllCall("GetProcessHeap", "Ptr"), "Ptr", A_ScriptHwnd,
                "UPtr", this.message, "UPtr", DllCall("GetCurrentThreadId", "UInt"), state, 6 * A_PtrSize)
            this.base_address := base_address
            this.code := code
            this.state := state
        } catch {
            DllCall("VirtualFree", "Ptr", base_address, "UPtr", 0, "UInt", 0x8000)
            throw
        }
    }

    static CodeBytes() {
        ; BEGIN generated callbacks
        if A_PtrSize == 8 {
            return {notify: 0, logmsg: 432, change: 880, drain: 944,
                data: "QVdBVkFVQVRWV1VTSIPsKEyJz0yJw0mJ1kiJzv8RSYnyicBIOUZQdSZIg2QkIAAxyUyJ8kmJ2EmJ+UH/UjBIg8QoW11fXkFc"
                . "QV1BXkFfw0mNclhIifFMidVB/1IYRTHkSIXbdAxCgDwjAE2NZCQBdfRIhf9Jiel0EEUx7UKAPC8ATY1tAXX16wNFMe1Jgf0A"
                . "AAABD4f1AAAASYH8AAAAAQ+H6AAAAEmDeWAAD4TdAAAAT408LEmDx0BJi0FwTAH4SD0AAAABD4fCAAAASYtJODHSTYn4/1UI"
                . "SYnpSIXAD4SqAAAASIMgAEyJeAhIg2AQAEmLSWBIiUgYTIlwIEiDYCgASInBSIPBQDHSSTnUdA5EigQTRIhEEEBI/8Lr7UiF"
                . "20gPRdlIiVgwSQHMMclJOc10DIoUD0GIFAxI/8Hr70iF/0wPROdMiWA4SYuJiAAAAEiFyXQFSIkB6wdJiYGAAAAASYmBiAAA"
                . "AE0BeXBJg3l4AHUaQYtRSEmLSUBFMcBFMcn/VShJielImEiJRXhIifFIg8QoW11fXkFcQV1BXkFfSf9hIAAAAAAAAAAAAAAA"
                . "QVdBVkFVQVRWV1VTSIPsOEyJw0iJzkiLvCSgAAAARYnNQYnW/xFJifKJwEg5RlB1KEyJbCQguQEAAABMifJJidhJiflB/1Iw"
                . "SIPEOFtdX15BXEFdQV5BX8NJjUpYSIlMJDBMidZB/1IYRTHkSIXbdAxCgDwjAE2NZCQBdfRIhf9JifF0DjHtgDwvAEiNbQF1"
                . "9usCMe1Igf0AAAABD4f3AAAASYH8AAAAAQ+H6gAAAEmDeWgAD4TfAAAATY08LEmDx0BJi0FwTAH4SD0AAAABD4fEAAAASYtJ"
                . "ODHSTYn4/1YISYnxSIXAD4SsAAAASIMgAEyJeAhIx0AQAQAAAEmLSWhIiUgYTIlwIEyJaChIicFIg8FAMdJJOdR0DkSKBBNE"
                . "iEQQQEj/wuvtSIXbSA9F2UiJWDBJAcwxyUg5zXQMihQPQYgUDEj/wevvSIX/TA9E50yJYDhJi4mIAAAASIXJdAVIiQHrB0mJ"
                . "gYAAAABJiYGIAAAATQF5cEmDeXgAdRpBi1FISYtJQEUxwEUxyf9WKEmJ8UiYSIlGeEiLTCQwSIPEOFtdX15BXEFdQV5BX0n/"
                . "YSAAAAAAAAAAAAAAAAAAAEFWVldTSIPsKEyJxkiJ10iNWVhJic5IidlB/1YYTInwSYl0/mBIidlIg8QoW19eQV5I/2AgAAAA"
                . "AAAAAAAAAABBV0FWVldTSIPsMEmJz0iNcVhIifFB/1cYSYu/gAAAAEiF/3RkSIsHSYmHgAAAAEiFwHUISYOniAAAAABIi0cI"
                . "SSlHcEiLRxBIi18YTYt0x2BIifFB/1cgTDnzdR1Ii0coTItPOEyLRzBIi08QSItXIEiJRCQgQf9XMEmLTzgx0kmJ+EH/VxDr"
                . "iUyJ+EmDZ3gASInxSIPEMFtfXkFeQV9I/2Ag"}
        } else {
            return {notify: 0, logmsg: 368, change: 736, drain: 784,
                data: "VVNXVoPsDItcJCyLbCQoi3QkIP8WifE7Rih1FWoAU1X/dCQwagD/URiDxCDpLAEAAI1BLIlEJAhQ/1EMMfa/AAAAAIXtdAwx"
                . "/4B8PQAAjX8BdfaF23QLMfaAPDMAjXYBdfeB/gAAAAGLVCQgD4fhAAAAgf8AAAABD4fVAAAAg3owAA+EywAAAI0MN4PBIItC"
                . "OAHIPQAAAAEPh7UAAABRagD/chyLRCQsiUwkEP9QBI0MN4PBIItUJCCFwA+EkgAAAIMgAIlIBINgCACLSjCJSAyLTCQkiUgQ"
                . "g2AUAInBg8EgiQwkMdI513QLikwVAIhMECBC6/GF7YsMJA9F6YloGAHPMck5znQJihQLiBQPQevzhdsPRPuJeByLVCQgi0pE"
                . "hcl0BIkB6wOJQkCJQkSLRCQEAUI4g3o8AHUYagBqAP9yJP9yIItEJDD/UBSLVCQgiUI8/3QkCP9SEIPEDF5fW13DAAAAAAAA"
                . "AAAAAAAAAABVU1dWg+wMi1wkMItsJCiLdCQg/xaJ8TtGKHUX/3QkLFNV/3QkMGoB/1EYg8Qg6TIBAACNQSyJRCQIUP9RDDH2"
                . "vwAAAACF7XQMMf+AfD0AAI1/AXX2hdt0CzH2gDwzAI12AXX3gf4AAAABi1QkIA+H5wAAAIH/AAAAAQ+H2wAAAIN6NAAPhNEA"
                . "AACNDDeDwSCLQjgByD0AAAABD4e7AAAAUWoA/3Ici0QkLIlMJBD/UASNDDeDwSCLVCQghcAPhJgAAACDIACJSATHQAgBAAAA"
                . "i0o0iUgMi0wkJIlIEItMJCyJSBSJwYPBIIkMJDHSOdd0C4pMFQCITBAgQuvxhe2LDCQPRemJaBgBzzHJOc50CYoUC4gUD0Hr"
                . "84XbD0T7iXgci1QkIItKRIXJdASJAesDiUJAiUJEi0QkBAFCOIN6PAB1GGoAagD/ciT/ciCLRCQw/1AUi1QkIIlCPP90JAj/"
                . "UhCDxAxeX1tdwwAAAAAAAFVTV1aLdCQci3wkGItcJBSNayxV/1MMiXS7MFX/UxBeX1tdwwAAAAAAAAAAAAAAAFVTV1aLdCQU"
                . "jUYsUP9WDIteQIXbdEiLA4lGQIXAdQSDZkQAi0MEKUY4i0MIi2sMi3yGMI1GLFD/VhA5/XUV/3MU/3Mc/3MY/3MQ/3MI/1YY"
                . "g8QUU2oA/3Yc/1YI66qDZjwAjUYsUP9WEF5fW13D"}
        }
        ; END generated callbacks
    }
}
