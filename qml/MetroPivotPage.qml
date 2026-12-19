pragma ComponentBehavior: Bound
import QtQuick

/*!
  A Windows Phone 8.1 style pivot page.

  The concrete page supplies the visible tabs through `tabs` and the page
  contents through `pages` (an array of Components). All page copies live in
  one horizontal Flickable, so dragging the content also moves the big pivot
  labels — no jump after the finger is released.
*/
MetroPage {
    id: root
    property string appTitle
    property var tabs: []
    property var pages: []
    property int currentIndex: 0
    // Optional inset for the content/header, e.g. when the window extends
    // underneath the transparent status bar.
    property int topPadding: 0

    readonly property int headerHeight: 18
    readonly property int tabsHeight: 76
    readonly property int contentTop: headerHeight + tabsHeight
    readonly property int labelSpacing: 24
    readonly property int pageCount: Math.max(1, tabs ? tabs.length : 1)

    // Several copies of the pages are visible; we keep the view in the middle
    // copy and jump one whole copy after a scroll, which makes the pivot cyclic.
    readonly property int copies: 5
    readonly property int cycleStart: Math.floor(copies / 2) * pageCount

    property bool _updatingIndex: false
    property bool _animating: false
    property bool _positioned: false

    // The page contents are instantiated explicitly into the flickable
    // container below.  Keeping the pages out of a ListView/PathView
    // delegate avoids the broken reparenting and lost anchors that happen
    // with `pragma ComponentBehavior: Bound`.
    function createPage(holder, index) {
        if (!root.pages || root.pages.length === 0)
            return null
        var component = root.pages[root.normMod(index, root.pages.length)]
        if (!component)
            return null
        var page = component.createObject(holder)
        // Pages are created while the window is still being sized, so the
        // holder may be 0x0 at this point.  Bind the page size to the holder
        // instead of copying a single (possibly zero) value, otherwise the
        // page would stay invisible after the first layout pass.
        if (page && !page.anchors.fill && page.width <= 0 && page.height <= 0) {
            page.width = Qt.binding(function() { return holder.width })
            page.height = Qt.binding(function() { return holder.height })
        }
        return page
    }

    // `pages` is assigned by the concrete pivot page after its children are
    // constructed, so fill the holders again whenever it changes.
    function buildPages() {
        if (!pagesRepeater)
            return
        for (let i = 0; i < pagesRepeater.count; i++) {
            let holder = pagesRepeater.itemAt(i)
            if (holder && holder.children.length === 0)
                root.createPage(holder, i)
        }
    }

    // Start in the middle copy as soon as the pager has a real width.  The
    // page is often instantiated before the window layout has run.
    function positionAtMiddle() {
        if (root._positioned || pager.width <= 0
                || pager.contentWidth < (root.cycleStart + 1) * pager.width)
            return
        root._positioned = true
        pager.contentX = root.cycleStart * pager.width
        root.syncCurrentIndex()
    }

    onPagesChanged: root.buildPages()
    Component.onCompleted: root.buildPages()

    function normMod(value, size) {
        if (size <= 0)
            return 0
        var result = value % size
        return result < 0 ? result + size : result
    }

    function signedMod(value, size) {
        var result = normMod(value, size)
        if (size > 1 && result > size / 2)
            result -= size
        return result
    }

    // Current, continuously changing page position (0 .. pageCount).
    function pivotPosition() {
        if (pager.width <= 0)
            return root.currentIndex
        return pager.contentX / pager.width - root.cycleStart
    }

    function tabAdvance(index) {
        var label = headerLabels.itemAt(index)
        return label ? label.implicitWidth + root.labelSpacing : 0
    }

    // Signed distance from the live pivot position to a tab label.
    function labelPhase(index) {
        var position = root.normMod(root.pivotPosition(), root.pageCount)
        return root.signedMod(index - position, root.pageCount)
    }

    function labelX(index) {
        var count = root.pageCount
        var position = root.normMod(root.pivotPosition(), count)
        var anchor = Math.round(position) % count
        var fraction = root.signedMod(position - anchor, count)
        var x = 16 - fraction * root.tabAdvance(anchor)
        var delta = root.signedMod(index - anchor, count)

        if (delta >= 0) {
            for (let forward = 0; forward < delta; forward++)
                x += root.tabAdvance(root.normMod(anchor + forward, count))
        } else {
            for (let backward = 1; backward <= -delta; backward++)
                x -= root.tabAdvance(root.normMod(anchor - backward,  count))
        }
        return x
    }

    function labelColor(index) {
        var distance = Math.min(1, Math.abs(root.labelPhase(index)))
        var channel = Math.round(255 - (255 - 0x55) * distance)
        return Qt.rgba(channel / 255, channel / 255, channel / 255, 1)
    }

    function syncCurrentIndex() {
        if (pager.width <= 0)
            return
        var page = Math.round(pager.contentX / pager.width) - root.cycleStart
        var next = root.normMod(page, root.pageCount)
        if (next !== root.currentIndex) {
            root._updatingIndex = true
            root.currentIndex = next
            root._updatingIndex = false
        }
    }

    // Snap back into the middle copy without any visible movement.
    function recenter() {
        if (pager.width <= 0)
            return
        var modelIndex = Math.round(pager.contentX / pager.width)
        var target = modelIndex
        if (modelIndex < root.cycleStart)
            target += root.pageCount
        else if (modelIndex >= root.cycleStart + root.pageCount)
            target -= root.pageCount

        if (target !== modelIndex)
            pager.contentX = target * pager.width
        root.syncCurrentIndex()
    }

    // Flickable has no snapMode, so finish a drag by animating to the
    // nearest page and then jump into the middle copy.
    function finishScroll() {
        if (pager.width <= 0) {
            root._animating = false
            return
        }
        if (root._animating)
            return

        var modelIndex = Math.round(pager.contentX / pager.width)
        var targetX = modelIndex * pager.width
        if (Math.abs(pager.contentX - targetX) > 0.5) {
            root._animating = true
            snapAnimation.from = pager.contentX
            snapAnimation.to = targetX
            snapAnimation.start()
            return
        }

        root.recenter()
        root._animating = false
    }

    function goToIndex(index) {
        if (pager.width <= 0)
            return
        var target = root.normMod(index, root.pageCount)
        var current = root.normMod(Math.round(root.pivotPosition()), root.pageCount)
        var delta = root.signedMod(target - current, root.pageCount)
        var from = pager.contentX / pager.width
        var to = Math.round(from) + delta

        slideAnimation.stop()

        root._animating = true
        root._updatingIndex = true
        root.currentIndex = target
        root._updatingIndex = false

        slideAnimation.from = pager.contentX
        slideAnimation.to = to * pager.width
        slideAnimation.start()
    }

    onCurrentIndexChanged: {
        if (!root._updatingIndex && !root._animating)
            root.goToIndex(root.currentIndex)
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"

        Column {
            anchors.fill: parent
            anchors.topMargin: root.topPadding

            // Small uppercase app title, as in Windows Phone 8.1.
            Text {
                width: parent.width
                height: root.headerHeight
                leftPadding: 16
                verticalAlignment: Text.AlignVCenter
                text: root.appTitle
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.Bold
                color: "#FFFFFF"
            }

            // Large pivot labels. Positions are driven by the real content
            // position, so the labels follow the finger while dragging.
            Item {
                id: tabsRow
                width: parent.width
                height: root.tabsHeight
                clip: true

                Repeater {
                    id: headerLabels
                    model: root.tabs

                    delegate: Text {
                        id: tabLabel
                        required property int index

                        x: root.labelX(tabLabel.index)
                        y: (root.tabsHeight - implicitHeight) / 2
                        text: root.tabs[tabLabel.index]
                        color: root.labelColor(tabLabel.index)
                        font.family: Theme.fontFamilyLight
                        font.pixelSize: 48
                        font.weight: Font.Light

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.goToIndex(tabLabel.index)
                        }
                    }
                }
            }

            // One flickable container for all copies of the pages.  Every
            // holder has exactly the size of the pivot content area, and the
            // real page components are created into it directly.
            Flickable {
                id: pager
                width: parent.width
                height: root.height - root.contentTop
                contentWidth: root.pageCount * root.copies * width
                contentHeight: height
                boundsBehavior: Flickable.DragAndOvershootBounds
                flickDeceleration: 1200
                maximumFlickVelocity: 2400
                clip: true

                Repeater {
                    id: pagesRepeater
                    model: root.pageCount * root.copies

                    delegate: Item {
                        id: pageHolder
                        required property int index

                        x: pageHolder.index * pager.width
                        y: 0
                        width: pager.width
                        height: pager.height

                        Component.onCompleted: root.createPage(pageHolder, pageHolder.index)
                    }
                }

                Component.onCompleted: root.positionAtMiddle()
                onWidthChanged: root.positionAtMiddle()
                onContentWidthChanged: root.positionAtMiddle()
                onContentXChanged: root.syncCurrentIndex()
                onMovementEnded: root.finishScroll()
                onFlickEnded: root.finishScroll()

                onContentXChanged: {
                    if (!parallaxAnimation.running) {
                        parallaxAnimation.to = pager.contentX * 0.55
                        parallaxAnimation.start()
                    }
                }
            }
        }
    }

    NumberAnimation {
        id: slideAnimation
        target: pager
        property: "contentX"
        duration: 280
        easing.type: Easing.OutCubic
        onStopped: {
            root.recenter()
            root._animating = false
        }
    }

    NumberAnimation {
        id: snapAnimation
        target: pager
        property: "contentX"
        duration: 220
        easing.type: Easing.OutCubic
        onStopped: {
            root.recenter()
            root._animating = false
        }
    }

    NumberAnimation {
        id: parallaxAnimation
        target: tabsRow
        property: "x"
        duration: 360
        easing.type: Easing.OutQuint
        onRunningChanged: {
            var offset = pager.contentX * 0.55
            tabsRow.x = offset
        }
    }
}
