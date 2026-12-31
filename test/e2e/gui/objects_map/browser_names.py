from gui.objects_map.names import statusDesktop_mainWindow

browserLayout = {
    "container": statusDesktop_mainWindow,
    "objectName": "browserLayout",
    "type": "BrowserLayout",
    "visible": True,
}
browserAddressField = {
    "container": browserLayout,
    "objectName": "browserAddressField",
    "type": "StatusTextField",
    "visible": True,
}
browserTabView = {
    "container": browserLayout,
    "type": "BrowserTabView",
    "visible": True,
}
browserNewTabButton = {
    "container": browserTabView,
    "type": "BrowserHeaderButton",
    "visible": True,
}
browserCrashedPage = {
    "container": browserLayout,
    "type": "CrashedWebPage",
    "visible": True,
}
browserOpenFailedText = {
    "container": browserLayout,
    "objectName": "openFailedText",
    "visible": True,
}
downloadPill = {
    "container": browserLayout,
    "objectName": "downloadPill",
    "visible": True,
}
