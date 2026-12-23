import shared.popups

import utils

NewsMessagePopup {
    id: root

    onLinkClicked: (link) => {
                       if (Utils.isStatusDeepLink(link))
                           Global.activateDeepLink(link)
                       else
                           Global.requestOpenLink(link)
                       close()
                   }
}
