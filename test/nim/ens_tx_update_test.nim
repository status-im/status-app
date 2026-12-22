import std/[json, options, tables, unittest]
import app_service/service/transaction/dto
import app_service/service/transaction/router_transactions_dto
import app_service/service/ens/dto/ens_username_dto
import app_service/service/ens/tx_update

proc ensSendDetails(sendType: SendType, username: string): SendDetailsDto =
  SendDetailsDto(sendType: ord(sendType), username: username)

suite "ENS transaction updates":
  test "a pending username confirms on its own chain and leaves the pending table":
    var pending = initTable[string, EnsUsernameDto]()
    pending.trackEnsTx(EnsUsernameDto(chainId: 1, username: "alice", txHash: "0xaa", txType: RegisterENS))

    let update = takeEnsTxUpdate(pending, 1, "0xaa", TxStatusSuccess, nil)

    check update.kind == EnsTxConfirmed
    check update.username == "alice"
    check update.txType == RegisterENS
    check update.chainId == 1
    check pending.len == 0

  test "a confirmation unknown to the app after a restart is read from the send details":
    var pending = initTable[string, EnsUsernameDto]()

    let update = takeEnsTxUpdate(pending, 11155111, "0xbb", TxStatusSuccess, ensSendDetails(SendType.ENSSetPubKey, "bob.eth"))

    check update.kind == EnsTxConfirmed
    check update.username == "bob.eth"
    check update.txType == SetPubKey
    check update.chainId == 11155111

  test "a revert unknown to the app is read from the send details":
    var pending = initTable[string, EnsUsernameDto]()

    let update = takeEnsTxUpdate(pending, 1, "0xcc", TxStatusFailed, ensSendDetails(SendType.ENSRelease, "carol"))

    check update.kind == EnsTxReverted
    check update.txType == ReleaseENS

  test "other transactions and pending statuses are ignored":
    var pending = initTable[string, EnsUsernameDto]()
    pending.trackEnsTx(EnsUsernameDto(chainId: 1, username: "alice", txHash: "0xaa", txType: RegisterENS))

    check takeEnsTxUpdate(pending, 1, "0xaa", TxStatusPending, nil).kind == EnsTxNone
    check takeEnsTxUpdate(pending, 1, "0xdd", TxStatusSuccess, ensSendDetails(SendType.Transfer, "")).kind == EnsTxNone
    check takeEnsTxUpdate(pending, 1, "0xdd", TxStatusSuccess, nil).kind == EnsTxNone
    check pending.len == 1

  test "pending usernames restored after a restart keep their hash and type":
    let restored = restorePendingEnsUsernames(%*[
      {"chainId": 1, "username": "alice", "txHash": "0xaa", "sendType": ord(SendType.ENSRegister)},
      {"chainId": 1, "username": "bob.eth", "txHash": "0xbb", "sendType": ord(SendType.ENSRelease)},
      {"chainId": 1, "username": "carol", "txHash": "0xcc", "sendType": ord(SendType.Transfer)}
    ])

    check restored.len == 2
    check restored[makeTxKey(1, "0xaa")].username == "alice"
    check restored[makeTxKey(1, "0xaa")].txType == RegisterENS
    check restored[makeTxKey(1, "0xbb")].txType == ReleaseENS

  test "every pending transaction of a name is restored after a restart":
    let restored = restorePendingEnsUsernames(%*[
      {"chainId": 1, "username": "alice", "txHash": "0xaa", "sendType": ord(SendType.ENSRelease)},
      {"chainId": 1, "username": "alice", "txHash": "0xbb", "sendType": ord(SendType.ENSRelease)}
    ])
    check restored.len == 2
    check pendingNames(restored).len == 1

  test "a name stays pending until each of its transactions settles":
    var pending = initTable[string, EnsUsernameDto]()
    pending.trackEnsTx(EnsUsernameDto(chainId: 1, username: "alice", txHash: "0xaa", txType: ReleaseENS))
    pending.trackEnsTx(EnsUsernameDto(chainId: 1, username: "alice", txHash: "0xbb", txType: ReleaseENS))
    pending.trackEnsTx(EnsUsernameDto(chainId: 11155111, username: "alice", txHash: "0xcc", txType: ReleaseENS))

    let first = takeEnsTxUpdate(pending, 1, "0xaa", TxStatusFailed, nil)
    check first.kind == EnsTxReverted
    check first.stillPending

    let second = takeEnsTxUpdate(pending, 1, "0xbb", TxStatusSuccess, nil)
    check second.kind == EnsTxConfirmed
    check not second.stillPending
    check pending.len == 1

  test "a settle read from the send details still sees the name's other transactions":
    var pending = initTable[string, EnsUsernameDto]()
    pending.trackEnsTx(EnsUsernameDto(chainId: 1, username: "alice", txHash: "0xbb", txType: ReleaseENS))

    let update = takeEnsTxUpdate(pending, 1, "0xaa", TxStatusFailed, ensSendDetails(SendType.ENSRelease, "alice"))
    check update.kind == EnsTxReverted
    check update.stillPending
    check pending.len == 1

  test "pending names list each name once per chain":
    var pending = initTable[string, EnsUsernameDto]()
    pending.trackEnsTx(EnsUsernameDto(chainId: 1, username: "alice", txHash: "0xaa", txType: ReleaseENS))
    pending.trackEnsTx(EnsUsernameDto(chainId: 1, username: "alice", txHash: "0xbb", txType: ReleaseENS))
    pending.trackEnsTx(EnsUsernameDto(chainId: 11155111, username: "alice", txHash: "0xcc", txType: RegisterENS))
    let names = pendingNames(pending)
    check names.len == 2
    check isPendingName(pending, 1, "alice")
    check not isPendingName(pending, 1, "bob")

  test "a confirmed name becomes the preferred name only on the app's chain, when none is set":
    check takesPreferredName("", txChainId = 1, appChainId = 1)
    check not takesPreferredName("", txChainId = 11155111, appChainId = 1)
    check not takesPreferredName("alice.eth", txChainId = 1, appChainId = 1)

  test "after a release the preferred name follows status-go's rule":
    let saved = some(@[
      EnsUsernameDto(chainId: 1, username: "alice.eth"),
      EnsUsernameDto(chainId: 11155111, username: "alice.eth"),
      EnsUsernameDto(chainId: 11155111, username: "bob.eth"),
      EnsUsernameDto(chainId: 1, username: "carol.eth")
    ])
    check preferredNameAfterRelease("dave.eth", "alice.eth", 1, 1, saved) == "dave.eth"
    # released on a chain the user is not on: the copy on the active chain stays
    check preferredNameAfterRelease("alice.eth", "alice.eth", 11155111, 1, saved) == "alice.eth"
    # released on the active chain: a copy on another chain does not keep it
    check preferredNameAfterRelease("alice.eth", "alice.eth", 1, 1, saved) == "carol.eth"
    check preferredNameAfterRelease("bob.eth", "bob.eth", 11155111, 11155111, saved) == "alice.eth"
    check preferredNameAfterRelease("bob.eth", "bob.eth", 11155111, 11155111,
      some(@[EnsUsernameDto(chainId: 11155111, username: "bob.eth")])) == ""

  test "after a release on another chain the next name comes from the active chain":
    let saved = some(@[
      EnsUsernameDto(chainId: 11155111, username: "alice.eth"),
      EnsUsernameDto(chainId: 11155111, username: "bob.eth"),
      EnsUsernameDto(chainId: 1, username: "carol.eth")
    ])
    check preferredNameAfterRelease("alice.eth", "alice.eth", 11155111, 1, saved) == "carol.eth"

  test "a failed usernames lookup leaves the preferred name alone":
    check preferredNameAfterRelease("alice.eth", "alice.eth", 1, 1, none(seq[EnsUsernameDto])) == "alice.eth"

  test "a reverted tx keeps a row that is still saved, and is unresolved when the lookup fails":
    let saved = some(@[EnsUsernameDto(chainId: 1, username: "alice.eth")])
    check revertOutcome(SetPubKey, 1, "alice.eth", saved) == RevertKeepsRow
    check revertOutcome(RegisterENS, 1, "bob.eth", saved) == RevertRemovesRow
    check revertOutcome(RegisterENS, 11155111, "alice.eth", saved) == RevertRemovesRow
    check revertOutcome(ReleaseENS, 1, "bob.eth", saved) == RevertKeepsRow
    check revertOutcome(ReleaseENS, 1, "bob.eth", none(seq[EnsUsernameDto])) == RevertKeepsRow
    check revertOutcome(RegisterENS, 1, "bob.eth", none(seq[EnsUsernameDto])) == RevertUnresolved

  test "unresolved reverts wait for a lookup that succeeds":
    var unresolved: UnresolvedReverts
    unresolved.add(1, "alice.eth", RegisterENS)
    unresolved.add(1, "bob.eth", SetPubKey)
    unresolved.add(1, "carol.eth", SetPubKey)
    unresolved.forget(1, "carol.eth")

    check unresolved.resolve(none(seq[EnsUsernameDto])).len == 0
    check unresolved.len == 2

    let decided = unresolved.resolve(some(@[EnsUsernameDto(chainId: 1, username: "alice.eth")]))
    check decided.len == 2
    check decided[0].ensUsername == "alice.eth"
    check decided[0].outcome == RevertKeepsRow
    check decided[1].ensUsername == "bob.eth"
    check decided[1].outcome == RevertRemovesRow
    check unresolved.len == 0

  test "a connection check started before a transaction of a name is stale for that name only":
    var guard: ConnectionCheckGuard
    let check = guard.startCheck()
    guard.noteTx(1, "alice.eth")
    check guard.isStale(check, 1, "alice.eth")
    check not guard.isStale(check, 1, "bob.eth")
    check not guard.isStale(check, 11155111, "alice.eth")

  test "a connection check started after a transaction of a name is fresh":
    var guard: ConnectionCheckGuard
    guard.noteTx(1, "alice.eth")
    let check = guard.startCheck()
    check not guard.isStale(check, 1, "alice.eth")
