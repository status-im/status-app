import QtQuick

QtObject {
    signal suggestedRoutesReady(string uuid, var pathModel, string errCode, string errDescription)
    signal transactionSent(string uuid, int chainId, bool approvalTx, string txHash, string error)
    signal successfullyAuthenticated(string uuid)
}
