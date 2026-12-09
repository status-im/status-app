import unittest

import app_service/service/network/enabled_fallback

type Net = object
  chainId: int
  isTest: bool
  isActive: bool
  isEnabled: bool

suite "chainIdsToReEnable":
  test "deactivating the only enabled chain re-enables all active chains of that mode":
    let networks = @[
      Net(chainId: 1, isTest: false, isActive: true, isEnabled: false),
      Net(chainId: 10, isTest: false, isActive: true, isEnabled: false),
      Net(chainId: 130, isTest: false, isActive: false, isEnabled: true),
      Net(chainId: 11155111, isTest: true, isActive: true, isEnabled: false),
    ]
    check chainIdsToReEnable(networks, isTest = false) == @[1, 10]

  test "nothing to do while another active chain stays enabled":
    let networks = @[
      Net(chainId: 1, isTest: false, isActive: true, isEnabled: true),
      Net(chainId: 10, isTest: false, isActive: true, isEnabled: false),
      Net(chainId: 130, isTest: false, isActive: false, isEnabled: true),
    ]
    check chainIdsToReEnable(networks, isTest = false).len == 0

  test "nothing to enable when no chain of the mode is active":
    let networks = @[
      Net(chainId: 1, isTest: false, isActive: false, isEnabled: false),
      Net(chainId: 11155111, isTest: true, isActive: true, isEnabled: true),
    ]
    check chainIdsToReEnable(networks, isTest = false).len == 0

  test "the other mode is left alone":
    let networks = @[
      Net(chainId: 1, isTest: false, isActive: true, isEnabled: true),
      Net(chainId: 11155111, isTest: true, isActive: true, isEnabled: false),
    ]
    check chainIdsToReEnable(networks, isTest = false).len == 0
    check chainIdsToReEnable(networks, isTest = true) == @[11155111]
