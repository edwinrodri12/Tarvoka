extends SceneTree
const Provider = preload("res://scripts/online/SupabaseSessionProviderV1.gd")
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const KEY := "sb_publishable_qa_test_only_123"
const A := "00000000-0000-0000-0000-000000000001"

func _initialize() -> void:
    create_timer(70.0).timeout.connect(_watchdog)
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Native QA watchdog: script did not complete")
    quit(2)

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
    # A provider refresh reserves the shared transport, including callers
    # such as Workshop that use the controller directly rather than lobby.
    assert(session.busy() and not session._api.busy())
    assert(not session.can_order())
    assert(not session.refresh_profile())
    assert(not session.refresh_workshop("catalogue"))
    assert(not session.download_workshop_map(A))
    assert(not session.rate_workshop_map(A,4))
    assert(not session.report_workshop_map(A,"other"))
    assert(not session._api.send("profile"))
    assert(not session.begin_session_renewal(previous))
    assert(not session.finish_session_renewal(previous))
    result=await provider.completed
    assert(not session.busy() and not session._api._suspended)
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
    # Controlled state-only race regression: the external session changes
    # while a provider verification is pending. Do not revoke the new session.
    provider._generation=session.session_generation()
    provider._phase="verify"
    assert(session.attach_session(args[0],A,"qa.external.token",true))
    provider._process(0.0)
    assert(not provider.busy() and not provider.has_session() and session.has_session())
    assert(session._api._token=="qa.external.token")
    var external_generation: int=session.session_generation()
    assert(session.begin_session_renewal(external_generation))
    assert(session.busy() and not session.refresh_profile())
    # A separate owner may replace the session; its token must not remain
    # suspended or be released/overwritten by the old renewal.
    assert(session.attach_session(args[0],A,"qa.replacement.token",true))
    assert(not session.busy() and not session._api._suspended)
    assert(not session.replace_renewed_session(external_generation,args[0],A,"qa.stale.token",true))
    assert(not session.finish_session_renewal(external_generation))
    assert(session._api._token=="qa.replacement.token")
    var replacement_generation: int=session.session_generation()
    assert(session.begin_session_renewal(replacement_generation))
    session.logout()
    assert(not session.busy() and not session._api._suspended)
    assert(not session.finish_session_renewal(replacement_generation))
    # An owned session is cleared when its provider exits the tree.
    assert(session.attach_session(args[0],A,"qa.owned.token",true))
    provider._generation=session.session_generation()
    provider._actor=A
    provider._refresh="qa_memory_only"
    provider._expires_at=Time.get_ticks_msec()+60000
    provider.queue_free()
    await process_frame
    assert(not session.has_session())
    session.queue_free()
    await process_frame
    print("PASS Supabase session adapter: verified identity, rotating renewal, logout, mismatch and redirect rejection")
    quit(0)
