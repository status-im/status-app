import std/unittest
import app_service/service/ens/names

suite "ENS names":
  test "a .eth name directly under eth is second level":
    check isEthSecondLevelName("alice.eth")
    check isEthSecondLevelName("Alice.ETH")

  test "subnames and other domains are not second level .eth names":
    check not isEthSecondLevelName("bob.base.eth")
    check not isEthSecondLevelName("alice.xyz")
    check not isEthSecondLevelName("eth")
    check not isEthSecondLevelName(".eth")
