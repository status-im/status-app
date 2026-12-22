import std/[importutils, json, unittest]
import app/core/eventemitter
import app/core/signals/types
import app/global/global_singleton
import app/global/user_profile
import app/modules/main/chat_section/controller as section_controller
import app/modules/main/chat_section/io_interface as section_io
import app/modules/main/chat_section/chat_content/controller as content_controller
import app/modules/main/chat_section/chat_content/io_interface as content_io
import app_service/service/chat/service as chat_service
import app_service/service/chat/dto/chat
import app_service/service/contacts/dto/contacts
import app_service/service/contacts/dto/contact_details
import app_service/service/contacts/service as contacts_service
import app_service/service/profile/service as profile_service
import app_service/service/settings/service as settings_service
import ./support/qt_app

privateAccess(UserProfile)
privateAccess(contacts_service.Service)
privateAccess(chat_service.Service)

ensureQtCoreApp()

const OwnKey = "0x0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8"
const OtherKey = "other-key"

type
  SectionDelegate = ref object of section_io.AccessInterface
    updated: seq[string]

  ContentDelegate = ref object of content_io.AccessInterface
    updated: seq[string]

method onContactDetailsUpdated(self: SectionDelegate, contactId: string) =
  self.updated.add(contactId)

method onContactDetailsUpdated(self: ContentDelegate, contactId: string) =
  self.updated.add(contactId)

proc signalWithImages(images: JsonNode): MessageSignal =
  MessageSignal.fromEvent(%* {"event": {"identityImages": images}})

proc rememberProfile(): tuple[pubKey, displayName, thumbnail, large: string] =
  let profile = singletonInstance.userProfile
  (profile.pubKey, profile.displayName, profile.thumbnailImage, profile.largeImage)

proc restoreProfile(saved: tuple[pubKey, displayName, thumbnail, large: string]) =
  let profile = singletonInstance.userProfile
  profile.pubKey = saved.pubKey
  profile.setDisplayName(saved.displayName)
  profile.setThumbnailImage(saved.thumbnail)
  profile.setLargeImage(saved.large)

suite "self-chat identity image signals":
  test "an image array and an image object both fill the local urls":
    let fromArray = signalWithImages(%* [
      {"type": "large", "localUrl": "http://media/large"},
      {"type": "thumbnail", "localUrl": "http://media/thumb"}
    ])
    check fromArray.identityImages.large == "http://media/large"
    check fromArray.identityImages.thumbnail == "http://media/thumb"

    let fromObject = signalWithImages(%* {
      "large": {"localUrl": "http://media/large-obj"},
      "thumbnail": {"localUrl": "http://media/thumb-obj"}
    })
    check fromObject.identityImages.large == "http://media/large-obj"
    check fromObject.identityImages.thumbnail == "http://media/thumb-obj"

  test "a non-image payload leaves the urls empty":
    let signal = signalWithImages(newJString("nope"))
    check signal.identityImages.large == ""
    check signal.identityImages.thumbnail == ""

suite "self-chat contact details":
  test "the live profile wins over a stale cache entry":
    let saved = rememberProfile()
    defer: restoreProfile(saved)
    let profile = singletonInstance.userProfile
    profile.setFixedData("self-alias", "key-uid", OwnKey, false, false)
    profile.setDisplayName("Live Name")
    profile.setThumbnailImage("http://thumb")
    profile.setLargeImage("http://large")

    let events = createEventEmitter()
    let service = contacts_service.newService(events, nil, nil, settings_service.newService(events))
    service.contacts[OwnKey] = ContactDetails(
      isCurrentUser: false,
      defaultDisplayName: "Stale",
      dto: ContactsDto(id: OwnKey, displayName: "Stale", alias: "stale"),
    )
    service.contacts[OtherKey] = ContactDetails(
      isCurrentUser: false,
      dto: ContactsDto(id: OtherKey, displayName: "Alice", alias: "Alice"),
    )

    let own = service.getContactDetails(OwnKey)
    check own.isCurrentUser
    check own.dto.displayName == "Live Name"
    check own.dto.image.thumbnail == "http://thumb"
    check own.dto.image.large == "http://large"

    let other = service.getContactDetails(OtherKey)
    check not other.isCurrentUser
    check other.dto.displayName == "Alice"

suite "self-chat profile image signal":
  test "a large-only image is applied and an empty signal leaves the profile":
    let saved = rememberProfile()
    defer: restoreProfile(saved)
    let profile = singletonInstance.userProfile
    profile.setLargeImage("sentinel-large")
    profile.setThumbnailImage("sentinel-thumb")

    let events = createEventEmitter()
    let service = profile_service.newService(events, nil, nil)
    service.init()

    events.emit(SignalType.Message.event, MessageSignal())
    check profile.getLargeImage() == "sentinel-large"
    check profile.getThumbnailImage() == "sentinel-thumb"

    events.emit(SignalType.Message.event, MessageSignal(
      identityImages: contacts.Images(large: "http://new-large")))
    check profile.getLargeImage() == "http://new-large"
    check profile.getThumbnailImage() == "sentinel-thumb"

    events.emit(SignalType.Message.event, MessageSignal(
      identityImages: contacts.Images(thumbnail: "http://new-thumb")))
    check profile.getThumbnailImage() == "http://new-thumb"
    check profile.getLargeImage() == "http://new-large"

suite "self-chat profile refresh subscriptions":
  setup:
    let saved = rememberProfile()
    let profile = singletonInstance.userProfile
    profile.pubKey = OwnKey

  teardown:
    restoreProfile(saved)

  test "a messenger section refreshes the own profile on name and image changes":
    let events = createEventEmitter()
    let delegate = SectionDelegate()
    let controller = section_controller.newController(delegate, "section", false, events,
      nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil)
    controller.init()
    defer: controller.delete()

    events.emit(contacts_service.SIGNAL_LOGGEDIN_USER_NAME_CHANGED, Args())
    events.emit(contacts_service.SIGNAL_LOGGEDIN_USER_IMAGE_CHANGED, Args())
    check delegate.updated == @[OwnKey, OwnKey]

  test "an open self chat refreshes and another one-to-one chat does not":
    let events = createEventEmitter()
    let chats = chat_service.newService(events, nil, nil)
    chats.chats[OwnKey] = ChatDto(id: OwnKey, chatType: ChatType.OneToOne)
    chats.chats[OtherKey] = ChatDto(id: OtherKey, chatType: ChatType.OneToOne)

    let ownDelegate = ContentDelegate()
    let otherDelegate = ContentDelegate()
    let own = content_controller.newController(ownDelegate, events, "section", OwnKey,
      false, false, nil, nil, nil, chats, nil, nil)
    let other = content_controller.newController(otherDelegate, events, "section", OtherKey,
      false, false, nil, nil, nil, chats, nil, nil)
    own.init()
    other.init()
    defer:
      own.delete()
      other.delete()

    events.emit(contacts_service.SIGNAL_LOGGEDIN_USER_NAME_CHANGED, Args())
    events.emit(contacts_service.SIGNAL_LOGGEDIN_USER_IMAGE_CHANGED, Args())
    check ownDelegate.updated == @[OwnKey, OwnKey]
    check otherDelegate.updated.len == 0
