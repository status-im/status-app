import StatusQ.Controls
import StatusQ.Core.Theme

StatusFlatButton {
    icon.color: hovered || highlighted || down || checked || text !== "" ? Theme.palette.primaryColor1
                                                                         : Theme.palette.directColor1
    tooltip.orientation: StatusToolTip.Orientation.Bottom
    tooltip.y: parent.height + Theme.padding
}
