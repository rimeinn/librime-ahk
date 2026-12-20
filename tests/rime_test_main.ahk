#Include test_runner.ahk

#Include ..\rime_api.ahk
#Include ..\rime_levers_api.ahk
#Include ..\utils\yaml.ahk

class RimeStringTests {
    Begin() {
        this.str1 := RimeString("Hello, World!")
        this.str2 := RimeString("你好，世界！")
        this.str3 := RimeString("🐇🐰")
        this.str4 := RimeString("床前明月光，疑是地上霜。`r`n举头望明月，低头思故乡。")
        this.str5 := RimeString("قد ومن فرنسا الإمتعاض, استراليا، وبريطانيا ما كما. حين بـ سبتمبر الأولى لمحاكم, يكن وحتّى منتصف ما. لمّ ويعزى وهولندا، قد, و دخول شعار نهاية نفس. عرض وإقامة للإتحاد عل, مع قام وبعد وتتحمّل, جُل خيار البرية المتّبعة إذ. لكون إستعمل لم هذا, تم به، أوزار والقرى.")
    }

    Test_Size() {
        TestRunner.Assert(this.str1.Size == 14)
        TestRunner.Assert(this.str2.Size == 19)
        TestRunner.Assert(this.str3.Size == 9)
        TestRunner.Assert(this.str4.Size == 75)
        TestRunner.Assert(this.str5.Size == 462)
    }

    Test_ToString() {
        TestRunner.Assert(String(this.str1) == "Hello, World!")
        TestRunner.Assert(String(this.str2) == "你好，世界！")
        TestRunner.Assert(String(this.str3) == "🐇🐰")
        TestRunner.Assert(String(this.str4) == "床前明月光，疑是地上霜。`r`n举头望明月，低头思故乡。")
        TestRunner.Assert(String(this.str5) == "قد ومن فرنسا الإمتعاض, استراليا، وبريطانيا ما كما. حين بـ سبتمبر الأولى لمحاكم, يكن وحتّى منتصف ما. لمّ ويعزى وهولندا، قد, و دخول شعار نهاية نفس. عرض وإقامة للإتحاد عل, مع قام وبعد وتتحمّل, جُل خيار البرية المتّبعة إذ. لكون إستعمل لم هذا, تم به، أوزار والقرى.")
    }

    End() {
        this.DeleteProp("str1")
        this.DeleteProp("str2")
        this.DeleteProp("str3")
    }
}

class RimeNullTerminatedStringArrayTests {
    Begin() {
        local values := ["Hello", "你好", "🐇🐰"]

        this.str_arr := RimeNullTerminatedStringArray(values)
        TestRunner.Assert(values.Length == 3)
    }

    Test_Basic() {
        TestRunner.Assert(this.str_arr.Length == 3)
        TestRunner.Assert(this.str_arr.Size == 4 * A_PtrSize + 22)
        TestRunner.Assert(
            NumGet(this.str_arr, 3 * A_PtrSize, "Ptr") == 0
        )
    }

    Test_Empty() {
        local str_arr := RimeNullTerminatedStringArray()

        TestRunner.Assert(str_arr.Length == 0)
        TestRunner.Assert(str_arr.Size == A_PtrSize)
        TestRunner.Assert(NumGet(str_arr, 0, "Ptr") == 0)
    }
}

class RimeTraitsTests {
    Begin() {
        this.traits := RimeTraits()
    }

    Test_Basic() {
        TestRunner.Assert(this.traits.data_size == 10 * A_PtrSize + A_IntSize + 2 * A_IntPaddingSize)
    }

    Test_ModulesAreNullTerminated() {
        this.traits.modules := ["default", "autohotkey"]
        TestRunner.Assert(NumGet(this.traits.__modules, 2 * A_PtrSize, "Ptr") == 0)
        TestRunner.Assert(this.traits.__modules.Length == 2) ; act like a native AutoHotkey array
        TestRunner.Assert(this.traits.modules.Length == 2)
        TestRunner.Assert(this.traits.modules[1] == "default")
        TestRunner.Assert(this.traits.modules[2] == "autohotkey")
    }

    End() {
        this.DeleteProp("traits")
    }
}

class RimeCandidatePreviewTests {
    Begin() {
        this.preview := RimeCandidatePreview()
        this.before := RimeString("before-")
        this.selected := RimeString("选择")
        this.after := RimeString("-after")
        NumPut("Ptr", this.before.Ptr, this.preview, RimeCandidatePreview.text_before_selection_offset)
        NumPut("Ptr", this.selected.Ptr, this.preview, RimeCandidatePreview.selected_text_offset)
        NumPut("Ptr", this.after.Ptr, this.preview, RimeCandidatePreview.text_after_selection_offset)
    }

    Test_Basic() {
        TestRunner.Assert(this.preview.data_size == 3 * A_PtrSize + A_IntPaddingSize)
        TestRunner.Assert(this.preview.text_before_selection == "before-")
        TestRunner.Assert(this.preview.selected_text == "选择")
        TestRunner.Assert(this.preview.text_after_selection == "-after")
    }

    End() {
        this.DeleteProp("preview")
        this.DeleteProp("before")
        this.DeleteProp("selected")
        this.DeleteProp("after")
    }
}

class RimeYamlTestApi {
    __New(collection_type) {
        this.collection_type := collection_type
        this.events := []
    }

    config_load_string(yaml) => 1

    config_begin_map(config, path) {
        return config == 1 && this.collection_type == "map" ? {key: "child", step: 0} : 0
    }

    config_begin_list(config, path) {
        return config == 1 && this.collection_type == "list" ? {key: "0", step: 0} : 0
    }

    config_next(iter) {
        iter.step += 1
        return iter.step == 1
    }

    config_get_item(config, key) => 2

    config_close(config) {
        this.events.Push("close:" . config)
    }

    config_end(iter) {
        this.events.Push("end")
    }
}

class RimeYamlFailingParser extends RimeYaml {
    _parse_str(obj, &val) {
        throw Error("Expected parse failure.")
    }
}

class RimeYamlTests {
    Test_MapCleanupOnFailure() {
        this.AssertCleanup("map")
    }

    Test_ListCleanupOnFailure() {
        this.AssertCleanup("list")
    }

    AssertCleanup(collection_type) {
        local api := RimeYamlTestApi(collection_type), yaml := RimeYamlFailingParser(api)

        try {
            yaml.load("ignored")
        } catch Error as err {
            TestRunner.Equal("Expected parse failure.", err.Message)
            TestRunner.Equal(3, api.events.Length)
            TestRunner.Equal("close:2", api.events[1])
            TestRunner.Equal("end", api.events[2])
            TestRunner.Equal("close:1", api.events[3])
            return
        }
        throw Error("Expected YAML parsing to fail.")
    }
}

class RimeApiDllLoadingTests {
    Test_LoadErrorsFallBack() {
        local original_librime_lib_dir := EnvGet("LIBRIME_LIB_DIR")

        try {
            EnvSet("LIBRIME_LIB_DIR", A_Temp . "\missing-librime-directory")
            local api := RimeApi({})
            TestRunner.Assert(RimeApi.rimeDll != 0)
        } finally {
            EnvSet("LIBRIME_LIB_DIR", original_librime_lib_dir)
        }
    }
}

Class RimeApiTests {
    NoopNotification(context_object, session_id, message_type, message_value) {
    }

    Begin() {
        api := RimeApi()
        traits := RimeTraits()
        traits.shared_data_dir := traits.user_data_dir := traits.prebuilt_data_dir := traits.staging_dir := "."
        traits.app_name := "rime.test"
        api.setup(traits)
        api.initialize(0)
        this.api := api
        this.levers := RimeLeversApi(api)
        this.na_msg := "API {} not available"
    }

    Test_All() {
        api := this.api

        TestRunner.Assert(api.data_size >= 98 * A_PtrSize + A_IntPaddingSize)
        TestRunner.Assert(RimeApi.set_log_handler_offset == 101 * A_PtrSize)
        TestRunner.Assert(RimeApi.struct_size == 102 * A_PtrSize)

        fn := "create_session"
        TestRunner.Assert(api.api_available(fn), Format(this.na_msg, fn))
        local test_session := api.create_session()
        TestRunner.Assert(0 !== test_session)

        fn := "get_context"
        TestRunner.Assert(api.api_available(fn), Format(this.na_msg, fn))
        ctx := api.get_context(test_session)
        TestRunner.Assert(0 !== ctx)
        try {
            TestRunner.Assert(0 == ctx.menu.num_candidates)
        } finally {
            TestRunner.Assert(api.free_context(ctx))
        }

        fn := "get_status"
        TestRunner.Assert(api.api_available(fn), Format(this.na_msg, fn))
        status := api.get_status(test_session)
        TestRunner.Assert(0 !== status)
        try {
            TestRunner.Assert(!status.is_composing)
        } finally {
            TestRunner.Assert(api.free_status(status))
        }

        candidate_preview_available := api.api_available("get_candidate_preview")
        TestRunner.Assert(candidate_preview_available == api.api_available("free_candidate_preview"))
        preview := api.get_candidate_preview(test_session)
        TestRunner.Assert(0 == preview)

        if candidate_preview_available {
            TestRunner.Assert(api.free_candidate_preview(RimeCandidatePreview()))
        } else {
            TestRunner.Assert(0 == api.free_candidate_preview(RimeCandidatePreview()))
        }

        fn := "destroy_session"
        TestRunner.Assert(api.api_available(fn), Format(this.na_msg, fn))
        TestRunner.Assert(api.destroy_session(test_session))


        levers := this.levers

        TestRunner.Assert(levers.data_size == 32 * A_PtrSize + A_IntPaddingSize)

        fn := "custom_settings_init"
        TestRunner.Assert(levers.api_available(fn), Format(this.na_msg, fn))
        custom_settings := levers.custom_settings_init("levers_test", "rime_test")
        TestRunner.Assert(!!custom_settings)

        fn := "customize_bool"
        TestRunner.Assert(levers.api_available(fn), Format(this.na_msg, fn))
        TestRunner.Assert(levers.customize_bool(custom_settings, "test_key", true))

        fn := "custom_settings_destroy"
        TestRunner.Assert(levers.api_available(fn), Format(this.na_msg, fn))
        levers.custom_settings_destroy(custom_settings)
    }

    Test_ApiCopiesLastFunctionPointer() {
        local ptr := DllCall("rime\rime_get_api", "CDecl Ptr")
        local size := A_IntSize + NumGet(ptr, 0, "Int")
        local setter := size >= RimeApi.struct_size ? NumGet(ptr, RimeApi.set_log_handler_offset, "Ptr") : 0

        TestRunner.Equal(setter, this.api.fp(RimeApi.set_log_handler_offset))
        TestRunner.Equal(!!setter, this.api.api_available("set_log_handler"))

        if this.api.api_available("free_candidate_preview") {
            TestRunner.Assert(this.api.fp(RimeApi.free_candidate_preview_offset)
                == NumGet(ptr, RimeApi.free_candidate_preview_offset, "Ptr"))
        } else {
            TestRunner.Assert(this.api.fp(RimeApi.change_page_offset)
                == NumGet(ptr, RimeApi.change_page_offset, "Ptr"))
            TestRunner.Assert(this.api.fp(RimeApi.get_candidate_preview_offset) == 0)
            TestRunner.Assert(this.api.fp(RimeApi.free_candidate_preview_offset) == 0)
        }
    }

    Test_LogHandlerUnavailable() {
        local api := RimeApi()

        ; Simulate a DLL with a full-size table but no implementation of this optional function.
        api.num_put("Int", RimeApi.struct_size - A_IntSize, RimeApi.data_size_offset)
        api.num_put("Ptr", 0, RimeApi.set_log_handler_offset)
        TestRunner.Assert(!api.api_available("set_log_handler"))
        TestRunner.Assert(!api.set_log_handler(0))
        TestRunner.Assert(!api.set_log_handler_raw(0))
    }

    ExpectRimeError(action) {
        try {
            action.Call()
        } catch RimeError {
            return
        }
        throw Error("Expected RimeError.")
    }

    OnLog(user_data, level, file, line, message) {
        try {
            this.ExpectRimeError(() => this.api.set_log_handler(0))
            this.ExpectRimeError(() => this.api.finalize())
            this.records.Push({user_data: user_data, level: level, file: StrGet(file, "UTF-8"),
                line: line, message: StrGet(message, "UTF-8")})
        } catch as err {
            this.callback_error := err
        }
    }

    Test_LogHandlerLifetime() {
        local handler := ObjBindMethod(this, "OnLog")
        local first_callback, second_callback, record

        if !this.api.api_available("set_log_handler") {
            TestRunner.Assert(!this.api.set_log_handler(handler))
            TestRunner.Assert(!this.api.set_log_handler(0))
            TestRunner.Equal(0, RimeApi.log_callback)
            return
        }

        this.records := []
        TestRunner.Assert(this.api.set_log_handler(handler, 1))
        first_callback := RimeApi.log_callback
        TestRunner.Assert(first_callback != 0)
        TestRunner.Assert(RimeApi().set_log_handler(handler, 42))
        second_callback := RimeApi.log_callback
        TestRunner.Assert(second_callback != 0 && second_callback != first_callback)

        this.ExpectRimeError(() => this.api.set_log_handler({}))
        this.ExpectRimeError(() => this.api.set_log_handler(handler, {}))
        TestRunner.Equal(second_callback, RimeApi.log_callback)

        ; librime logs the input synchronously before looking up the session.
        this.api.simulate_key_sequence(0, "日志")
        if this.HasOwnProp("callback_error") {
            throw this.callback_error
        }
        TestRunner.Assert(this.records.Length > 0, "Expected a log record from librime.")
        record := this.records[1]
        TestRunner.Equal(42, record.user_data)
        TestRunner.Equal(RimeLogLevel.INFO, record.level)
        TestRunner.Assert(record.file != "" && record.line > 0)
        TestRunner.Assert(InStr(record.message, "日志"))

        TestRunner.Assert(this.api.set_log_handler(0))
        TestRunner.Equal(0, RimeApi.log_callback)
        this.records := []
        this.api.simulate_key_sequence(0, "after reset")
        TestRunner.Equal(0, this.records.Length)
        TestRunner.Assert(this.api.set_log_handler(0))

        ; Leave a handler installed for End() to check finalize() cleanup.
        TestRunner.Assert(this.api.set_log_handler((*) => 0))
    }

    Test_NotificationCallbackLifetime() {
        local first_callback, notification_handler := ObjBindMethod(this, "NoopNotification")
        local busy := RimeApi()
        busy.DefineProp("is_maintenance_mode", {Call: (*) => true})
        this.ExpectRimeError(() => busy.set_notification_handler(notification_handler))

        this.api.set_notification_handler(notification_handler, 0)
        first_callback := RimeApi.notification_callback
        TestRunner.Assert(first_callback != 0)

        busy.set_notification_handler(notification_handler, 0)
        this.ExpectRimeError(() => busy.set_notification_handler_raw(0))
        TestRunner.Assert(RimeApi.notification_callback != 0)
        TestRunner.Assert(RimeApi.notification_callback != first_callback)

        first_callback := RimeApi.notification_callback
        this.ExpectRimeError(() => this.api.set_notification_handler({}, 0))
        TestRunner.Assert(RimeApi.notification_callback == first_callback)
        TestRunner.Assert(this.api.set_notification_handler(0))
        TestRunner.Equal(0, RimeApi.notification_callback)
        this.api.set_notification_handler(notification_handler, 0)
    }

    Test_RawHandlers() {
        local notify := CallbackCreate(Record, "C", 4)
        local log := CallbackCreate(Record, "C", 5)
        local session := this.api.create_session(), last_context := 0

        Record(context, *) {
            last_context := context
        }

        ; The test owns these AHK callbacks and only uses them for synchronous calls.
        try {
            this.api.set_notification_handler((*) => 0)
            this.api.set_notification_handler_raw(notify, 23)
            this.api.set_option(session, "ascii_mode", !this.api.get_option(session, "ascii_mode"))
            TestRunner.Equal(23, last_context)
            this.api.set_notification_handler_raw(0)
            if this.api.set_log_handler_raw(log, 45) {
                this.api.simulate_key_sequence(0, "raw")
                TestRunner.Equal(45, last_context)
                this.api.set_log_handler((*) => 0)
            }
        } finally {
            this.api.set_notification_handler_raw(0)
            this.api.set_log_handler_raw(0)
            CallbackFree(notify)
            CallbackFree(log)
            this.api.destroy_session(session)
        }
    }

    End() {
        local rime_dll := RimeApi.rimeDll

        this.api.finalize()
        TestRunner.Assert(RimeApi.notification_callback == 0)
        TestRunner.Assert(RimeApi.log_callback == 0)
        TestRunner.Assert(RimeApi.rimeDll == rime_dll)
        this.DeleteProp("api")
        this.DeleteProp("levers")
        this.DeleteProp("na_msg")
    }
}

class RimeWorkerCallbackTests {
    OnEvent(context, id, first, args*) {
        try {
            TestRunner.Equal(this.owner, DllCall("GetCurrentThreadId", "UInt"))
            if args.Length == 1 {
                TestRunner.Equal(42, context)
                if StrGet(first, "UTF-8") == "deploy" {
                    this.events.Push(StrGet(args[1], "UTF-8"))
                }
            } else {
                TestRunner.Equal(69, context)
                if InStr(StrGet(first, "UTF-8"), "deployer.cc") && InStr(StrGet(args[2], "UTF-8"), "tasks ran") {
                    this.worker_logs += 1
                }
            }
        } catch as err {
            this.callback_error := err
        }
    }

    CheckDelivery() {
        if this.HasOwnProp("callback_error") {
            throw this.callback_error
        }
        TestRunner.Equal(2, this.events.Length)
        TestRunner.Equal("start", this.events[1])
        TestRunner.Equal("success", this.events[2])
        if this.logging {
            TestRunner.Assert(this.worker_logs > 0, "Expected a log from the deployment worker.")
        }
        this.events := []
        this.worker_logs := 0
    }

    Test_MaintenanceAndSync() {
        local api := RimeApi(), traits := RimeTraits(), handler := ObjBindMethod(this, "OnEvent")
        local dir := A_Temp . "\librime-ahk-" . DllCall("GetCurrentProcessId") . "-" . A_TickCount
        this.owner := DllCall("GetCurrentThreadId", "UInt")
        this.events := []
        this.worker_logs := 0
        TestRunner.Assert(!DirExist(dir))
        DirCreate(dir)
        try {
            FileAppend("config_version: '1.0'`nschema_list:`n  - schema: probe`n", dir . "\default.yaml", "UTF-8-RAW")
            FileAppend("schema:`n  schema_id: probe`n  name: Probe`n  version: '1.0'`n",
                dir . "\probe.schema.yaml", "UTF-8-RAW")
            traits.shared_data_dir := traits.user_data_dir := traits.log_dir := dir
            traits.app_name := "rime.callbacks"
            this.logging := api.set_log_handler(handler, 69)
            api.setup(traits)
            api.set_notification_handler(handler, 42)
            api.initialize(0)

            ; No message pump while blocked in join. It must flush the queue before returning.
            TestRunner.Assert(api.start_maintenance(true))
            api.join_maintenance_thread()
            this.CheckDelivery()

            ; A script with an active message loop also receives worker events without joining.
            TestRunner.Assert(api.sync_user_data())
            Loop 500 {
                if this.events.Length >= 2 || this.HasOwnProp("callback_error") {
                    break
                }
                Sleep(10)
            }
            this.CheckDelivery()
            api.join_maintenance_thread()

            ; Leave records queued across replacement. Neither new handler should receive stale data.
            local prior := Critical("On")
            try {
                TestRunner.Assert(api.sync_user_data())
                DllCall(api.fp(RimeApi.join_maintenance_thread_offset), "CDecl")
                api.set_notification_handler(handler, 42)
                api.set_log_handler(handler, 69)
                api.join_maintenance_thread()
                TestRunner.Equal(0, this.events.Length)
                TestRunner.Equal(0, this.worker_logs)
            } finally {
                Critical(prior)
            }
            TestRunner.Assert(api.sync_user_data())
        } finally {
            api.finalize()
            DirDelete(dir, true)
        }
        this.CheckDelivery()
        TestRunner.Equal(0, RimeApi.log_callback)
        TestRunner.Equal(0, RimeApi.notification_callback)
    }
}

try {
    results := TestRunner.Run(RimeStringTests, RimeNullTerminatedStringArrayTests, RimeTraitsTests,
        RimeCandidatePreviewTests, RimeYamlTests, RimeApiDllLoadingTests, RimeApiTests, RimeWorkerCallbackTests)
    failures := TestRunner.WriteJUnit(results, A_ScriptDir . "\junit.xml")
    TestRunner.Print(results, "*")
    ExitApp(failures ? 1 : 0)
} catch as err {
    FileAppend("Uncaught exception: " . err.Message . "`n  at " . err.File . ":" . err.Line
        . "`nStack:`n" . err.Stack . "`n", "*")
    ExitApp 1
}
