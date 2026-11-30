import QtQuick

import StatusQ.Core.Theme
import StatusQ.Components.private

// One icon of an inline link, filling the square it is given: an
// emoji, a round avatar image or letter, an image or a glyph. The views are
// shared by every icon, so an icon costs this Loader and the view it shows.
Loader {
    // One of the icons InlineLinkUtils.definition() returns.
    property var icon: null
    property color linkColor: Theme.palette.primaryColor1
    // An avatar image that failed to load; its letter is shown instead.
    property string failedImage

    active: !!icon
    sourceComponent: icon?.emoji ? InlineLinkIconViews.emoji
                   : icon?.avatar ? (icon.image && icon.image !== failedImage ? InlineLinkIconViews.avatarImage
                                                                              : InlineLinkIconViews.avatarLetter)
                   : icon?.image ? InlineLinkIconViews.image : InlineLinkIconViews.glyph
}
