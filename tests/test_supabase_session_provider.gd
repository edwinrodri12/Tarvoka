extends SceneTree
const Provider = preload("res://scripts/online/SupabaseSessionProviderV1.gd")
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const KEY := "sb_publishable_qa_test_only_123"
const A := "00000000-0000-0000-0000-000000000001"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    assert(args.size()==2)
    var session=Controller.new()
    root.add_child(session)
    assert(session.configure_test_journal(args[1]))
    var provider=Provider.new()
    root.add_child(provider)
    assert(not provider.configure(session,args[0],args[0],"sb_secret_test_only_123",true))
    assert(not provider.configure(session,args[0]+"/unexpected",args[0],KEY,true))
    assert(provider.configure(session,args[0],args[0],KEY,true))
    assert(not provider.sign_in("bad email","test"))
    assert(not provider.sign_in("qa@example.invalid",""))
    assert(provider.sign_in("qa@example.invalid","test-password-only"))
    assert(provider.busy() and not session.has_session())
    var result: Dictionary=await provider.completed
    assert(result=={"ok":true})
    assert(provider.has_session() and session.has_session() and session._actor==A)
    var previous: int=session.session_generation()
    assert(provider.renew())
    result=await provider.completed
    assert(result=={"ok":true})
    assert(provider.has_session() and session.session_generation()>previous and session._actor==A)
    assert(session._api._token=="qa.token.two")
    provider.logout_local()
    assert(not provider.has_session() and not session.has_session() and provider._refresh.is_empty())
    # Token response claims A; independent /user returns B.
    assert(provider.sign_in("qa@example.invalid","test-password-only"))
    result=await provider.completed
    assert(result=={"ok":false,"code":"invalid_response"})
    assert(not session.has_session() and provider._candidate.is_empty())
    # Redirect is never followed and no token is attached.
    assert(provider.sign_in("qa@example.invalid","test-password-only"))
    result=await provider.completed
    assert(not result["ok"] and not session.has_session())
    assert(not provider.busy() and provider._refresh.is_empty())
    provider.queue_free()
    session.queue_free()
    await process_frame
    print("PASS Supabase session adapter: verified identity, rotating renewal, logout, mismatch and redirect rejection")
    quit(0)
