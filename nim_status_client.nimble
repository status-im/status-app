# Package

version       = "0.1.0"
author        = "Status Research & Development GmbH"
description   = "Desktop client for the Status Network built with Nim and Qt"
license       = "MPL2"
srcDir        = "src"
# No `bin`: make builds the client; nimble owns the Nim packages only.

requires "nim == 2.2.12"  # 2.2.4-2.2.8 cannot compile wallet_section/all_tokens

# The Nim libraries status-go links. These lines must match
# vendor/status-go/status_go.nimble.
requires "https://github.com/logos-messaging/nim-sds#8f7fee08f0256c1788089e756182c8be0a621930"
requires "https://github.com/status-im/nim-token-lists#4df3308a32b0f3da18ef0d37d26fa9f1195f8b9e"
requires "chronos#0de7b335d0ad5557ad5ba71a4b7662f7b201750e"

requires "https://github.com/status-im/nim-chronicles.git#e7f87336d2fa47b7752b42f0be4cabd5663a5e5c"  # chronicles
requires "https://github.com/status-im/nim-confutils.git#36f3115ca350f40841ac0eecc7dfa5fe7790c864"  # confutils
requires "https://github.com/status-im/nim-stew.git#232673b2c2ec5ef05962ad8082878869b3b6d084"  # stew
requires "https://github.com/status-im/nim-stint.git#c3e76a01580ae2ac0e62fbd04040722f8f22b84d"  # stint
requires "https://github.com/status-im/nim-json-serialization#5bd1d25bf33ad63093dfd949435bc92d6d722a75"  # json_serialization
requires "https://github.com/status-im/nim-web3.git#aa40059eb54f516031025aefccae5c221c0a27a9"  # web3
requires "https://github.com/status-im/nim-eth.git#9a9b0b2cc998cacbfc9e335e49e56eb4d247bf7f"  # eth
requires "https://github.com/arnetheduck/nim-result.git#06deae1c81fd27b6c94bbc7cd0e619b6905d49da"  # results
requires "https://github.com/nitely/nim-regex.git#2c41f0b2fee9fe78cf22f029bc854a77ac2e9768"  # regex
requires "https://github.com/cheatfate/nimcrypto.git#423ea4fed8de6f4544b7e3b30d868f527ed3b947"  # nimcrypto
requires "https://github.com/pragmagic/uuids.git#42052ba362a9cd4685463edb3781beeb9b8e547e"  # uuids
requires "https://github.com/status-im/nim-keycard-go.git#de7eec7d550161b8fac3d5f19b8c752d5e6d689f"  # keycard_go
requires "https://github.com/status-im/nim-taskpools.git#4acdc6ef005a93dba09f902ed75197548cf7b451"  # taskpools
requires "https://github.com/seaqt/nim-seaqt.git#03780b0b9624bdf94cab23a30edad239365ca4ba"  # seaqt (branch qt-6.12)
requires "https://github.com/seaqt/nimqml-seaqt.git#1b0050b8d49623296f9982845cabf71ec70cb2a0"  # nimqml
requires "https://github.com/status-im/nim-qtcamera#01fcedd967abc35d5255a008b9008177926ba2cc"  # qtcamera
requires "https://github.com/status-im/nim-qrscan#5e66fe20d1a7913d25599515cc6faad2aeae7a2b"  # qrscan
# Transitive packages, pinned to the revisions the app was built with as submodules.
requires "isaac == 0.2.0"  # isaac (uuids); by version: uuids requires it by version
requires "https://github.com/status-im/nim-secp256k1.git#d8f1288b7c72f00be5fc2c5ea72bf5cae1eafb15"  # secp256k1 (eth)
requires "https://github.com/status-im/nim-metrics.git#a1296caf3ebb5f30f51a5feae7749a30df2824c2"  # metrics (eth)
requires "https://github.com/status-im/nim-zlib.git#c9e64574438e69f3dd9b64da048f9fffc89e2809"  # zlib (websock)
requires "https://github.com/status-im/nim-serialization#b5473564e80a4908cf6c5a038e4c4a6ca7de2223"  # serialization (json_serialization)
requires "https://github.com/vacp2p/nim-intops.git#d30bd41f7492a21e4e0baeafac493978a010568f"  # intops (stint)
requires "https://github.com/status-im/nim-faststreams.git#50889cd16ec8771106cdd0eeea460039e8571e06"  # faststreams (serialization)
requires "https://github.com/status-im/nim-protobuf-serialization#24ddb65800b351268412840b19a33c6b61bb3046"  # protobuf_serialization (sds)
requires "https://github.com/status-im/nim-snappy#b2ccd8eb5ee67afccc0617a595d71dfebf621390"  # snappy (eth)
requires "https://github.com/nitely/nim-unicodedb.git#8938e71cdb3332b8a16eb27a6984c8565ea4643e"  # unicodedb (regex)
