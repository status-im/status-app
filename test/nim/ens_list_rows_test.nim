import std/unittest
import app_service/service/ens/dto/ens_username_dto
import app_service/service/ens/list_rows
import app_service/service/ens/tx_update
import app_service/service/transaction/dto

suite "ENS username rows on load":
  test "a saved name stays, and a pending short name gains the Status domain":
    let rows = rowsOnLoad(
      @[EnsUsernameDto(chainId: 1, username: "alice.eth")],
      @[EnsUsernameDto(chainId: 1, username: "bob")])

    check rows.len == 2
    check rows[0] == EnsListRow(chainId: 1, ensUsername: "alice.eth", isPending: false)
    check rows[1] == EnsListRow(chainId: 1, ensUsername: "bob.stateofus.eth", isPending: true)

  test "a pending transaction marks a saved name pending":
    let rows = rowsOnLoad(
      @[EnsUsernameDto(chainId: 1, username: "alice.stateofus.eth")],
      @[EnsUsernameDto(chainId: 1, username: "alice")])

    check rows == @[EnsListRow(chainId: 1, ensUsername: "alice.stateofus.eth", isPending: true)]

  test "a pending .eth name is kept, and another chain stays separate":
    let rows = rowsOnLoad(@[], @[
      EnsUsernameDto(chainId: 1, username: "alice.eth"),
      EnsUsernameDto(chainId: 11155111, username: "alice.eth")
    ])

    check rows == @[
      EnsListRow(chainId: 1, ensUsername: "alice.eth", isPending: true),
      EnsListRow(chainId: 11155111, ensUsername: "alice.eth", isPending: true)
    ]

suite "ENS username row after a transaction":
  test "a failed send and an unknown action leave the row":
    check rowChangeOnSent(RegisterENS, sendFailed = true).kind == EnsRowUnchanged
    check rowChangeOnSent(Unknown, sendFailed = false).kind == EnsRowUnchanged

  test "register and connect add a pending row, and release only marks it":
    check rowChangeOnSent(RegisterENS, sendFailed = false) == EnsRowChange(kind: EnsRowAddPending, isPending: true)
    check rowChangeOnSent(SetPubKey, sendFailed = false).kind == EnsRowAddPending
    check rowChangeOnSent(ReleaseENS, sendFailed = false).kind == EnsRowMarkPending

  test "a confirmed release removes the row":
    check rowChangeOnConfirmed(ReleaseENS, nameInList = true, stillPending = false).kind == EnsRowRemove
    check rowChangeOnConfirmed(ReleaseENS, nameInList = false, stillPending = true).kind == EnsRowRemove

  test "a confirmed register clears pending, or adds the row when it is missing":
    let cleared = rowChangeOnConfirmed(RegisterENS, nameInList = true, stillPending = false)
    check cleared.kind == EnsRowUpdatePendingAndClearConnection
    check not cleared.isPending

    let waiting = rowChangeOnConfirmed(SetPubKey, nameInList = true, stillPending = true)
    check waiting.kind == EnsRowUpdatePendingAndClearConnection
    check waiting.isPending

    let added = rowChangeOnConfirmed(RegisterENS, nameInList = false, stillPending = false)
    check added.kind == EnsRowAdd
    check not added.isPending

  test "a revert leaves a still-pending name and waits when the lookup fails":
    check rowChangeOnReverted(stillPending = true, outcome = RevertRemovesRow).kind == EnsRowUnchanged
    check rowChangeOnReverted(stillPending = false, outcome = RevertUnresolved).kind == EnsRowUnchanged

  test "a settled revert removes an unsaved name and rechecks a saved one":
    check rowChangeOnReverted(stillPending = false, outcome = RevertRemovesRow).kind == EnsRowRemove
    check rowChangeOnReverted(stillPending = false, outcome = RevertKeepsRow).kind == EnsRowClearPendingAndRecheck

suite "ENS connection result on the list":
  test "only a saved name from a fresh check is applied":
    check connectionResultApplies(nameIsConfirmed = true, checkIsStale = false)
    check not connectionResultApplies(nameIsConfirmed = false, checkIsStale = false)
    check not connectionResultApplies(nameIsConfirmed = true, checkIsStale = true)
    check not connectionResultApplies(nameIsConfirmed = false, checkIsStale = true)

suite "ENS pending username search":
  test "a pending name matches with or without the Status domain, on its chain":
    let pending = @[
      EnsUsernameDto(chainId: 1, username: "alice"),
      EnsUsernameDto(chainId: 11155111, username: "bob.eth")
    ]
    check ensNameIsPending(1, "alice", pending)
    check ensNameIsPending(1, "alice.stateofus.eth", pending)
    check not ensNameIsPending(11155111, "alice", pending)
    check ensNameIsPending(11155111, "bob.eth", pending)
    check not ensNameIsPending(1, "carol.eth", pending)
