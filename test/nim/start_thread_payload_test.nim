import std/[json, unittest]

import backend/chat

suite "startThreadFromNewMessage payload":
  test "carries payment requests on the thread root":
    let paymentRequests = %* [
      {"amount": "1000000", "symbol": "ETH", "receiver": "0xabc", "chainId": 1, "tokenKey": "1-0x0"}
    ]
    let payload = startThreadFromNewMessagePayload("chat-1", "hello", 1, "",
      newJArray(), newJArray(), paymentRequests, "my thread")
    let message = payload[0]["message"]
    check message.hasKey("paymentRequests")
    check message["paymentRequests"] == paymentRequests
    check payload[0]["threadName"].getStr == "my thread"
    check not payload[0].hasKey("imagePaths")

  test "carries the root album paths in order":
    let paths = @["/first.png", "/second.png"]
    let payload = startThreadFromNewMessagePayload("chat-1", "caption", 7, "",
      newJArray(), newJArray(), newJArray(), "", paths)
    check payload[0]["imagePaths"] == %paths
    check payload[0]["message"]["text"].getStr() == "caption"
