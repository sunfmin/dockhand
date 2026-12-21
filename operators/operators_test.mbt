// tide-cli skeleton 40, 62ff86dbfb44db5e: tide-cli upgrade rewrites this file while the hash matches the rest of it; delete this line to keep your edits.

///|
/// A store with the tables of operators, in a directory of its own, which
/// `body` uses and the test then removes.
async fn with_operators(body : async (@db.Store) -> Unit) -> Unit {
  @scratch.with_dir("operators", async fn(root) {
    let path = "\{root}/operators.db"
    let store = @db.open(path, migrations=[], tables=@operators.tables)
    defer store.close()
    body(store)
  })
}

///|
/// A credential issued to `operator` of `role`: it and its token.
fn issued(
  store : @db.Store,
  operator : String,
  role~ : String = "admin",
) -> (@operators.Credential, String) raise {
  store.write(dry_run=false, tx => {
    @operators.issue(tx, operator~, role~, contact="\{operator}@example.com")
  }).0
}

///|
/// Why `body` was refused, or a failure when it was not.
fn refused(body : () -> Unit raise) -> @operators.OperatorError raise {
  try body() catch {
    @operators.Bad(why) => @operators.Bad(why)
    @operators.NoPlan(why) => @operators.NoPlan(why)
    @operators.PlanUsed => @operators.PlanUsed
    @operators.PlanExpired => @operators.PlanExpired
    @operators.PlanChanged(plan) => @operators.PlanChanged(plan)
    error => fail("refused for another reason: \{error}")
  } noraise {
    _ => fail("not refused")
  }
}

///|
async test "a credential is shown once and kept as its hash; it verifies to its operator and role until revoked" {
  with_operators(store => {
    let (credential, token) = issued(store, "ana", role="viewer")
    assert_true(token.has_prefix(@operators.prefix))
    assert_eq(@operators.verify(store, token), credential)
    assert_eq(credential.role, "viewer")
    // The store holds no token, only its hash.
    let dumped = store.dump().stringify()
    assert_true(!dumped.contains(token[@operators.prefix.length():].to_owned()))
    let (_, second) = issued(store, "ana")
    let (bo, _) = issued(store, "bo")
    store.write(dry_run=false, tx => {
      @operators.revoke(tx, @operators.live(tx, operator="ana"))
    })
    |> ignore
    for token in [token, second] {
      assert_eq(
        refused(() => @operators.verify(store, token) |> ignore),
        Bad("it was revoked"),
      )
    }
    assert_eq(store.read(tx => @operators.live(tx)), [bo])
    assert_eq(
      refused(() => @operators.verify(store, "op_nosuch") |> ignore),
      Bad("no operator was issued it"),
    )
    assert_eq(
      refused(() => @operators.verify(store, "x.y.z") |> ignore),
      Bad("it is no operator's credential"),
    )
  })
}

///|
async test "a credential's issue and revoke are changes, with no token and nothing personal" {
  with_operators(store => {
    let (_, token) = issued(store, "ana")
    store.write(dry_run=false, tx => @operators.revoke(tx, @operators.live(tx)))
    |> ignore
    let (changes, _) = store.changes(None)
    assert_eq(changes.length(), 2)
    let text = ToJson::to_json(changes).stringify()
    assert_true(
      !text.contains(token) && !text.contains("example.com"),
      msg=text,
    )
    assert_true(text.contains("\"kind\":\"credential\""), msg=text)
  })
}

///|
async test "the audit is appended to and the store refuses every update and delete of it" {
  with_operators(store => {
    @operators.audit(
      store,
      who="ana",
      request={ "command": "doctor" },
      outcome="answered",
    )
    @operators.audit(
      store,
      who="anyone",
      request={ "command": "doctor" },
      outcome="no_credential",
    )
    assert_eq(@operators.audited(store).map(row => (row.who, row.outcome)), [
      ("ana", "answered"),
      ("anyone", "no_credential"),
    ])
    for
      sql in [
        "UPDATE audit SET outcome = 'answered'", "DELETE FROM audit", "DELETE FROM audit WHERE who = 'anyone'",
      ] {
      let why = try {
        store.write(dry_run=false, tx => tx.execute(sql, [])) |> ignore
        ""
      } catch {
        @db.Failed(why) => why
        _ => "another error"
      }
      assert_true(
        why.contains("the audit is only ever appended to"),
        msg="\{sql}: \{why}",
      )
    }
    assert_eq(@operators.audited(store).length(), 2)
  })
}

///|

///|
async test "a plan is confirmed once by its operator for its request in its time while it still holds; refused nothing runs" {
  with_operators(store => {
    // The request as it is sent: its confirm id is no part of what it asks.
    let request = (confirm : String?) => {
      let request : Map[String, Json] = {
        "command": "operator",
        "verb": "revoke",
      }
      if confirm is Some(id) {
        request["confirm"] = Json::string(id)
      }
      Json::object(request)
    }
    let now = @operators.now()
    let world = Ref("ends 1 credential")
    let runs = Ref(0)
    let irreversible = (
      who : String,
      request : Json,
      confirm : String?,
      now : Int64,
    ) => {
      @operators.irreversible(
        store,
        who~,
        request~,
        confirm~,
        _ => world.val,
        tx => {
          tx.execute("UPDATE plans SET plan = plan", [])
          runs.val += 1
          runs.val
        },
        now~,
      )
    }
    guard irreversible("ana", request(None), None, now) is Planned(plan) else {
      fail("not planned")
    }
    assert_eq(plan.expires, now + @operators.PLAN_MS)
    assert_eq(plan.plan, "ends 1 credential")
    let confirm = (id : String, who : String, request : Json, now : Int64) => {
      irreversible(who, request, Some(id), now) |> ignore
    }
    assert_eq(
      refused(() => confirm("nosuch", "ana", request(Some("nosuch")), now)),
      NoPlan("no plan has the id `nosuch`"),
    )
    // Another operator, or another request: no plan of theirs.
    assert_true(
      refused(() => confirm(plan.id, "bo", request(Some(plan.id)), now))
      is NoPlan(_),
    )
    assert_true(
      refused(() => confirm(plan.id, "ana", { "command": "x" }, now))
      is NoPlan(_),
    )
    // The world moved: what it would do now is refused with it.
    world.val = "ends 2 credentials"
    assert_eq(
      refused(() => confirm(plan.id, "ana", request(Some(plan.id)), now)),
      PlanChanged("ends 2 credentials"),
    )
    world.val = "ends 1 credential"
    assert_eq(
      refused(() => {
        confirm(
          plan.id,
          "ana",
          request(Some(plan.id)),
          now + @operators.PLAN_MS,
        )
      }),
      PlanExpired,
    )
    assert_eq(runs.val, 0)
    // The request confirmed carries its id, or not: the same request.
    assert_eq(
      irreversible("ana", request(Some(plan.id)), Some(plan.id), now),
      Ran(1),
    )
    assert_eq(
      refused(() => confirm(plan.id, "ana", request(None), now)),
      PlanUsed,
    )
    assert_eq(runs.val, 1)
  })
}

///|
async test "bearer verifies an op_ token as an operator's credential and hands any other to the user's verifier" {
  with_operators(store => {
    let (credential, token) = issued(store, "ana")
    let user : (String) -> String raise = token => "user of \{token}"
    assert_eq(@operators.bearer(store, token, user~), Operator(credential))
    assert_eq(@operators.bearer(store, "x.y.z", user~), User("user of x.y.z"))
    assert_eq(
      refused(() => @operators.bearer(store, "op_nosuch", user~) |> ignore),
      Bad("no operator was issued it"),
    )
  })
}
