/*
 * SPDX-License-Identifier: Apache-2.0
 * Copyright (C) 2020 Raspberry Pi Ltd
 */

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../qmlcomponents"

import RpiImager

WizardStepBase {
    id: root
    
    readonly property HWListModel hwmodel: ImageWriterSingleton.getHWList()
    readonly property OSListModel osmodel: ImageWriterSingleton.getOSList()
    
    title: qsTr("Choose a firmware image")
    subtitle: qsTr("Select the firmware release to install on your gateway")
    showNextButton: true
    nextButtonEnabled: !osListUnavailable && oslist.count > 0 && !!wizardContainer
                       && wizardContainer.selectedOsId.length > 0

    readonly property var osCapabilities: [
        "customizationSupported", "piConnectAvailable", "secureBootAvailable",
        "passwordlessSudoAvailable", "userRequired", "eulaRequired",
        "ccRpiAvailable", "ifAndFeaturesAvailable"
    ]

    // The one place a choice of OS is recorded. A capability not named is
    // off, so nothing is inherited from the image chosen before.
    function recordOsChoice(id, name, capabilities) {
        var c = root.wizardContainer
        c.selectedOsId = id
        c.selectedOsName = name
        for (var i = 0; i < root.osCapabilities.length; i++) {
            var capability = root.osCapabilities[i]
            c[capability] = capabilities[capability] === true
        }
        c.eulaAccepted = false
    }

    property alias oslist: oslist
    property alias osswipeview: osswipeview
    property string categorySelected: ""
    property bool modelLoaded: false
    // Property to trigger cache status re-evaluation when cache changes
    property int cacheStatusVersion: 0
    
    // Connect to cache status changes
    Connections {
        target: ImageWriterSingleton
        function onCacheStatusChanged() {
            // Save scroll position before updating cache status (which causes all delegates to re-evaluate)
            var savedContentY = oslist.contentY
            root.cacheStatusVersion++
            // Restore scroll position after cache status update
            Qt.callLater(function() {
                oslist.contentY = savedContentY
            })
        }
    }
    
    signal updatePopupRequested(var url, string version)
    signal defaultEmbeddedDriveRequested(var drive)
    
    // Forward the nextClicked signal as next() function
    function next() {
        root.nextClicked()
    }
    
    // Common handler functions for OS selection
    function handleOSSelection(modelData, fromKeyboard, fromMouse) {
        if (fromKeyboard === undefined) {
            fromKeyboard = true  // Default to keyboard since this is called from keyboard handlers
        }
        if (fromMouse === undefined) {
            fromMouse = false  // Default to not from mouse
        }
        
        // Check if this is a sublist item - if so, navigate to it
        if (modelData && root.isOSsublist(modelData)) {
            root.selectOSitem(modelData, true, fromMouse)
        } else if (modelData && typeof(modelData.subitems_url) === "string" && modelData.subitems_url === "internal://back") {
            // Back button - just navigate back without auto-advancing
            root.selectOSitem(modelData, false, fromMouse)
        } else {
            // Regular OS selection
            const selected = modelData && root.selectOSitem(modelData, false, fromMouse)

            // For keyboard selection of concrete OS items, automatically advance to next step
            if (fromKeyboard && selected) {
                // Use Qt.callLater to ensure the OS selection completes first
                Qt.callLater(function() {
                    if (root.nextButtonEnabled) {
                        root.next()
                    }
                })
            }
        }
    }
    
    function handleOSNavigation(modelData) {
        // Right arrow key: only navigate to sublists, ignore regular OS items
        if (modelData && root.isOSsublist(modelData)) {
            root.selectOSitem(modelData, true, false)
        }
    }
    
    function handleBackNavigation() {
        osswipeview.decrementCurrentIndex()
        root.categorySelected = ""
        // Rebuild focus order when returning to main list
        root.rebuildFocusOrder()
    }
    
    function initializeListViewFocus(listView) {
        // No-op: Do not auto-select first item to avoid unwanted highlighting on load
    }

    Component.onCompleted: {
        // Try initial load in case data is already available
        onOsListPreparedHandler()

        // Register the OS list for keyboard navigation
        root.registerFocusGroup("os_list", function(){
            var items = []
            if (catalogStatus.visible)
                return [retryButton]
            // Only include the currently active list view
            var currentPage = osswipeview.itemAt(osswipeview.currentIndex)
            items.push(currentPage ? currentPage : oslist)
            return items
        }, 0)

        // Initial focus will automatically go to title, then subtitle, then first control (handled by WizardStepBase)
        _focusFirstItemInCurrentView()
    }

    Connections {
        target: ImageWriterSingleton
        function onOsListPrepared() {
            onOsListPreparedHandler()
        }
        function onOsListUnavailableChanged() {
            if (root.osListUnavailable)
                root.modelLoaded = false
            onOsListPreparedHandler()
        }
        function onHwFilterChanged() {
            // Hardware filter changed (device selected) - reload OS list to apply new filter
            if (root.modelLoaded && root.osmodel) {
                root.osmodel.reload()
            }
        }
    }

    // No-op (previous auto-focus/auto-select logic removed to avoid stealing click timing)
    function _focusFirstItemInCurrentView() {}
    
    // Ensure the clicked selection is visually highlighted in the current list view
    function _highlightMatchingEntryInCurrentView(selectedModel) {
        var currentView = osswipeview.currentItem
        if (!currentView || !currentView.model || typeof currentView.model.get !== "function") {
            return
        }
        for (var i = 0; i < currentView.count; i++) {
            var entry = currentView.model.get(i)
            if (entry && entry.name === selectedModel.name && entry.url === selectedModel.url) {
                currentView.currentIndex = i
                break
            }
        }
    }
    
    // Track whether OS list is unavailable (no data loaded)
    readonly property bool osListUnavailable: ImageWriterSingleton.isOsListUnavailable
    
    // Content
    content: [
    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        
        // Explain an unavailable or empty firmware catalog.
        Rectangle {
            id: catalogStatus
            objectName: "osListOfflineBanner"
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? bannerContent.implicitHeight + Style.spacingMedium * 2 : 0
            visible: root.osListUnavailable || oslist.count === 0
            onVisibleChanged: root.requestFocusRebuild()
            color: Style.titleBackgroundColor
            
            RowLayout {
                id: bannerContent
                anchors.fill: parent
                anchors.leftMargin: Style.spacingMedium
                anchors.rightMargin: Style.spacingMedium
                anchors.topMargin: Style.spacingSmall
                anchors.bottomMargin: Style.spacingSmall
                spacing: Style.spacingMedium
                
                Text {
                    text: "⚠"
                    font.pointSize: Style.fontSizeFormLabel
                    color: Style.formLabelColor
                    Accessible.ignored: true
                }
                
                Text {
                    text: root.osListUnavailable
                          ? qsTr("Unable to download the firmware catalog. Check your connection and try again.")
                          : qsTr("No firmware is available for this gateway model.")
                    font.pointSize: Style.fontSizeDescription
                    font.family: Style.fontFamily
                    color: Style.formLabelColor
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                }
                
                ImButton {
                    id: retryButton
                    objectName: "osListRetryButton"
                    text: qsTr("Retry")
                    accessibleDescription: qsTr("Retry downloading the firmware catalog")
                    onClicked: {
                        ImageWriterSingleton.beginOSListFetch()
                    }
                }
            }
        }
        
        // OS selection area - fill available space without extra chrome/padding
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            
            // OS SwipeView for navigation between categories
            SwipeView {
                id: osswipeview
                objectName: "osCategorySwipeView"
                anchors.fill: parent
                interactive: false
                visible: !root.osListUnavailable && oslist.count > 0
                clip: true
                focus: false  // Don't let SwipeView steal focus from its children
                activeFocusOnTab: false

                onCurrentIndexChanged: {
                    _focusFirstItemInCurrentView()
                    // Rebuild focus order when switching between main list and sublists
                    root.rebuildFocusOrder()
                    // Ensure the current view gets focus when SwipeView index changes
                    Qt.callLater(function() {
                        var currentView = osswipeview.currentItem
                        if (currentView && typeof currentView.forceActiveFocus === "function") {
                            currentView.forceActiveFocus()
                        }
                    })
                }
                    
                    // Main OS list
                    OSSelectionListView {
                        // Population changes here are navigation, not
                        // arrival: descending into a category replaces the
                        // rows. "A device was connected" would be wrong, and
                        // the swipe view already moves focus, which is what
                        // announces the new list.
                        announcePopulationChanges: false
                        id: oslist
                        objectName: "osList"
                        model: root.osmodel
                        delegate: osdelegate
                        accessibleName: {
                            var count = oslist.count
                            var name = qsTr("Operating system list")
                            
                            if (count === 0) {
                                name += ". " + qsTr("No operating systems")
                            } else if (count === 1) {
                                name += ". " + qsTr("1 operating system")
                            } else {
                                name += ". " + qsTr("%1 operating systems").arg(count)
                            }
                            
                            // The sublist says how to come back out of a
                            // category; this said nothing about how to get
                            // into one, though Right does it here.
                            name += ". " + qsTr("Use arrow keys to navigate, Enter or Space to select, Right arrow to open a category, Control and Enter to open the entry's web page")
                            return name
                        }
                        accessibleDescription: ""
                        
                        // Connect to our OS selection handler
                        osSelectionHandler: root.handleOSSelection
                        
                        onRightPressed: function(index, item, modelData) {
                            root.handleOSNavigation(modelData)
                        }

                        onWebPressed: function(index, item) {
                            if (item && typeof item.openWebsite === "function")
                                item.openWebsite()
                        }
                        
                        Component.onCompleted: {
                            root.initializeListViewFocus(oslist)
                        }
                        
                        onCountChanged: {
                            root.initializeListViewFocus(oslist)
                        }
                    }
            }
        }
    }
    ]
    
    // OS delegate component
    Component {
        id: osdelegate
        
        Item {
            id: delegateItem
            
            required property int index
            required property string name
            required property string description
            required property string icon
            required property string release_date
            required property string url
            required property string extract_sha256
            required property QtObject model
            required property double image_download_size
            required property var devices
            // Both come off the repository and both were carried this far and
            // drawn by nothing: the tooltip below, and the link at the end of
            // the row, are where they arrive.
            required property string website
            required property string tooltip

            // The address is repository text, and opening one hands it to the
            // desktop, where a scheme the browser does not own reaches some
            // other handler entirely. Only a page is offered, and an entry
            // naming anything else shows no link at all rather than a link
            // that refuses.
            readonly property bool websiteOpenable:
                typeof(delegateItem.website) === "string"
                && /^https?:\/\/./i.test(delegateItem.website)

            // Opening the page, in one place. The pointer and the
            // accessibility press action both arrive here, so neither can
            // drift from the other, and a test can shadow it rather than
            // launching a browser on the machine running the suite.
            function openWebsite() {
                if (!delegateItem.websiteOpenable)
                    return
                if (ImageWriterSingleton)
                    ImageWriterSingleton.openUrl(delegateItem.website)
                else
                    Qt.openUrlExternally(delegateItem.website)
            }
            
            // Get reference to the containing ListView
            // IMPORTANT: Cache ListView.view in a property for reliable access.
            // This delegate is shared between the main OS list and dynamically created sublists.
            // Using ListView.view directly in bindings can be unreliable, so we cache it here.
            // This enables proper highlighting for both keyboard and mouse navigation in all lists.
            property var parentListView: ListView.view
            
            width: parentListView ? parentListView.width : 200
            // Let content determine height for balanced vertical padding
            height: Math.max(80, row.implicitHeight + Style.spacingSmall + Style.spacingMedium)
            
            // Accessibility properties
            Accessible.role: Accessible.ListItem
            Accessible.name: delegateItem.name + ". " + delegateItem.description + (delegateItem.release_date !== "" ? ". " + qsTr("Released: %1").arg(delegateItem.release_date) : "")
            Accessible.focusable: true
            Accessible.ignored: false
            Accessible.selectable: true
            // The chosen OS, not the highlight the arrow keys move.
            Accessible.selected: !!root.wizardContainer && delegateItem.name !== ""
                                 && root.wizardContainer.selectedOsName === delegateItem.name
            // Switch access and voice control select by action, not by key.
            // As a click: selects without advancing, unlike Return.
            Accessible.onPressAction: delegateItem.activate()

            function activate() {
                if (delegateItem.parentListView) {
                    delegateItem.parentListView.currentSelectionIsFromMouse = true
                    delegateItem.parentListView.itemSelected(delegateItem.index, delegateItem)
                }
            }

            Rectangle {
                id: osbgrect
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                // Delegate highlighting: Works together with ListView's built-in highlight system
                // DO NOT disable ListView's highlight - both systems work in harmony
                color: (delegateItem.parentListView && delegateItem.parentListView.currentIndex === delegateItem.index) ? Style.listViewHighlightColor :
                       (osMouseArea.containsMouse ? Style.listViewHoverRowBackgroundColor : Style.listViewRowBackgroundColor)
                radius: 0
                // Unconditional: SelectionListView.qml records why the
                // conditional form fed back into the layout.
                anchors.rightMargin: Style.scrollBarWidth
                Accessible.ignored: true
                
                MouseArea {
                    id: osMouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor
                    
                    onPressed: {
                        if (delegateItem.parentListView) {
                            if (!delegateItem.parentListView.activeFocus) {
                                delegateItem.parentListView.forceActiveFocus()
                            }
                        }
                    }

                    onClicked: delegateItem.activate()
                    
                    onDoubleClicked: {
                        // Double-click acts like pressing Return - select and advance
                        if (delegateItem.parentListView) {
                            delegateItem.parentListView.itemDoubleClicked(delegateItem.index, delegateItem)
                        }
                    }

                    // What the repository wrote about this entry, shown where
                    // it costs no room: on the row, on hover, only when there
                    // is one.
                    ToolTip.visible: osMouseArea.containsMouse
                                     && typeof(delegateItem.tooltip) === "string"
                                     && delegateItem.tooltip.length > 0
                    ToolTip.text: CommonStrings.plainText(delegateItem.tooltip)
                    ToolTip.delay: 600
                }
                
                RowLayout {
                    id: row
                    anchors.fill: parent
                    anchors.leftMargin: Style.listItemPadding
                    anchors.rightMargin: Style.listItemPadding
                    anchors.topMargin: Style.spacingSmall
                    anchors.bottomMargin: Style.spacingMedium
                    spacing: Style.spacingMedium
                    
                    // OS Icon
                    Image {
                        id: osicon
                        source: delegateItem.icon
                        cache: true
                        asynchronous: true
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        // Rasterize vector sources at device pixel ratio to avoid aliasing/blurriness on HiDPI
                        sourceSize: Qt.size(Math.round(Layout.preferredWidth * Screen.devicePixelRatio), Math.round(Layout.preferredHeight * Screen.devicePixelRatio))
                        visible: source.toString().length > 0

                        Rectangle {
                            anchors.fill: parent
                            color: "transparent"
                            border.color: Style.titleSeparatorColor
                            border.width: 1
                            radius: 0
                            visible: parent.status === Image.Error
                        }
                    }
                    
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Style.spacingXXSmall
                        
                        Text {
                            text: delegateItem.name
                            textFormat: Text.PlainText
                            font.pointSize: Style.fontSizeFormLabel
                            font.family: Style.fontFamilyBold
                            font.bold: true
                            color: Style.formLabelColor
                            Layout.fillWidth: true
                            Accessible.ignored: true
                        }
                        
                        Text {
                            text: delegateItem.description
                            textFormat: Text.PlainText
                            font.pointSize: Style.fontSizeDescription
                            font.family: Style.fontFamily
                            color: Style.textDescriptionColor
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            Accessible.ignored: true
                        }
                        // Download or cache status
                        Text {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            color: Style.textMetadataColor
                            font.pointSize: Style.fontSizeSmall
                            font.family: Style.fontFamily
                            visible: delegateItem.url.length > 0
                            text: !visible ? ""
                                : root.cacheStatusVersion >= 0 && ImageWriterSingleton.isCached(delegateItem.url, delegateItem.extract_sha256)
                                ? qsTr("Cached on your computer")
                                : delegateItem.image_download_size > 0
                                  ? qsTr("Online - %1 download").arg(ImageWriterSingleton.formatSize(delegateItem.image_download_size))
                                  : qsTr("Online")
                            Accessible.ignored: true
                        }
                        
                        Text {
                            textFormat: Text.PlainText
                            text: delegateItem.release_date !== "" ? qsTr("Released: %1").arg(delegateItem.release_date) : ""
                            font.pointSize: Style.fontSizeSmall
                            font.family: Style.fontFamily
                            color: Style.textMetadataColor
                            Layout.fillWidth: true
                            visible: delegateItem.release_date !== ""
                            Accessible.ignored: true
                        }
                    }

                    // The entry's own page. Sixteen points at the end of the
                    // row, and no room taken at all on the entries that have
                    // no page -- which is most of them -- because an invisible
                    // item is given no space by the layout.
                    Image {
                        id: websiteLink
                        objectName: "osWebsiteLink"
                        source: "../icons/ic_info_16px.png"
                        visible: delegateItem.websiteOpenable
                        opacity: websiteMouseArea.containsMouse ? 1.0 : 0.55
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        Layout.alignment: Qt.AlignVCenter
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        sourceSize: Qt.size(Math.round(16 * Screen.devicePixelRatio),
                                            Math.round(16 * Screen.devicePixelRatio))

                        // Announced and pressable, so it is not mouse-only for
                        // anyone driving this with an assistive technology.
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("About %1").arg(delegateItem.name)
                        Accessible.description: qsTr("Open this operating system's web page in your browser")
                        Accessible.ignored: !visible
                        Accessible.onPressAction: delegateItem.openWebsite()

                        MouseArea {
                            id: websiteMouseArea
                            anchors.fill: parent
                            anchors.margins: -4     // easier to hit than 16 points
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            // Consumed here: clicking the link is not choosing
                            // the operating system, and the row beneath would
                            // otherwise select on the same press.
                            onClicked: function (mouse) {
                                mouse.accepted = true
                                delegateItem.openWebsite()
                            }
                            ToolTip.visible: containsMouse
                            ToolTip.text: qsTr("Open %1's web page")
                                              .arg(CommonStrings.plainText(delegateItem.name))
                            ToolTip.delay: 400
                        }
                    }
                }
            }
        }
    }
    
    // Sublist page component
    Component {
        id: suboslist
        
        OSSelectionListView {
            // Population changes here are navigation, not
            // arrival: descending into a category replaces the
            // rows. "A device was connected" would be wrong, and
            // the swipe view already moves focus, which is what
            // announces the new list.
            announcePopulationChanges: false
            id: sublistview
            objectName: "osSublistView"
            model: ListModel {
                id: sublistModel
                
                // Notify accessibility system when the model changes
                onCountChanged: {
                    // Force accessibility update by briefly toggling and restoring focus
                    if (sublistview.activeFocus) {
                        Qt.callLater(function() {
                            // The accessibleName binding will re-evaluate with the new count
                            // Force the screen reader to re-announce by resetting focus
                            var parent = sublistview.parent
                            if (parent) {
                                parent.forceActiveFocus()
                                Qt.callLater(function() {
                                    // Checked again: two deferred hops
                                    // separate this from the count change,
                                    // and navigating away in between tears
                                    // the view down. A reference to a
                                    // destroyed object reads as null, so
                                    // the outer guard says nothing about
                                    // whether it is still here now.
                                    if (sublistview)
                                        sublistview.forceActiveFocus()
                                })
                            }
                        })
                    }
                }
            }
            delegate: osdelegate
            accessibleName: {
                // Subtract 1 from count because the first item is the "Back" button, not an OS
                var osCount = Math.max(0, sublistview.count - 1)
                var name = qsTr("Operating system category")
                
                if (osCount === 0) {
                    name += ". " + qsTr("No operating systems")
                } else if (osCount === 1) {
                    name += ". " + qsTr("1 operating system")
                } else {
                    name += ". " + qsTr("%1 operating systems").arg(osCount)
                }
                
                name += ". " + qsTr("Use arrow keys to navigate, Enter or Space to select, Left arrow to go back, Control and Enter to open the entry's web page")
                return name
            }
            accessibleDescription: ""
            
            // Connect to our OS selection handler
            osSelectionHandler: root.handleOSSelection
            
            onRightPressed: function(index, item, modelData) {
                root.handleOSNavigation(modelData)
            }

            onWebPressed: function(index, item) {
                if (item && typeof item.openWebsite === "function")
                    item.openWebsite()
            }

            onLeftPressed: {
                console.log("Sublist onLeftPressed handler called")
                root.handleBackNavigation()
            }
            
            Component.onCompleted: {
                // Build the back entry dynamically to support translations
                sublistModel.append({
                    url: "",
                    icon: "../icons/ic_chevron_left_40px.svg",
                    extract_size: 0,
                    image_download_size: 0,
                    extract_sha256: "",
                    contains_multiple_files: false,
                    release_date: "",
                    subitems_url: "internal://back",
                    subitems_json: "",
                    name: CommonStrings.back,
                    description: qsTr("Go back to main menu"),
                    tooltip: "",
                    website: "",
                    eula_url: "",
                    init_format: "",
                    capabilities: "",
                    devices: []
                })
                
                // Ensure this sublist can receive keyboard focus
                forceActiveFocus()
                root.initializeListViewFocus(sublistview)
            }
        }
    }

    // OS selection functions (adapted from OSPopup.qml)
    function selectOSitem(model, navigateOnly, fromMouse) {
        if (navigateOnly === undefined) {
            navigateOnly = false
        }
        if (fromMouse === undefined) {
            fromMouse = false
        }
        
        if (isOSsublist(model)) {
            // Navigate to sublist (whether navigateOnly is true or false)
            categorySelected = model.name
            var lm = newSublist()
            populateSublistInto(lm, model)
            // Navigate to sublist
            osswipeview.incrementCurrentIndex()
            // Ensure focus is on the new view and select first item for navigation consistency
            _focusFirstItemInCurrentView()
            Qt.callLater(function() {
                var currentView = osswipeview.currentItem
                if (currentView) {
                    // Set currentIndex to 0 for sublists - user explicitly navigated here
                    currentView.currentIndex = 0
                    if (typeof currentView.forceActiveFocus === "function") {
                        currentView.forceActiveFocus()
                    }
                }
            })
        } else if (typeof(model.subitems_url) === "string" && model.subitems_url === "internal://back") {
            // Back button - just navigate back without setting any OS selection
            osswipeview.decrementCurrentIndex()
            categorySelected = ""
        } else if (typeof(model.url) === "string" && ImageWriterSingleton.isHttpUrl(model.url)) {
            ImageWriterSingleton.setSrc(
                model.url,
                model.image_download_size,
                model.extract_size,
                typeof(model.extract_sha256) != "undefined" ? model.extract_sha256 : "",
                typeof(model.contains_multiple_files) != "undefined" ? model.contains_multiple_files : false,
                categorySelected,
                model.name,
                typeof(model.init_format) != "undefined" ? model.init_format : "",
                typeof(model.release_date) != "undefined" ? model.release_date : "",
                typeof(model.bmap_url) != "undefined" ? model.bmap_url : ""
            )
            ImageWriterSingleton.setSWCapabilitiesList(model.capabilities)
            ImageWriterSingleton.setEulaUrl(typeof(model.eula_url) === "string" ? model.eula_url : "")

            // Interfaces need both the board and the image, and an image
            // that can apply them: cc_raspberry_pi, or rpi-preseed.
            var interfaces = ImageWriterSingleton.imageSupportsInterfaceCustomisation() && (
                ImageWriterSingleton.checkHWAndSWCapability("i2c") ||
                ImageWriterSingleton.checkHWAndSWCapability("spi") ||
                ImageWriterSingleton.checkHWAndSWCapability("onewire") ||
                ImageWriterSingleton.checkHWAndSWCapability("serial") ||
                ImageWriterSingleton.checkHWAndSWCapability("usb_otg"))
            root.recordOsChoice(model.url, model.name, {
                customizationSupported: ImageWriterSingleton.imageSupportsCustomization(),
                piConnectAvailable: ImageWriterSingleton.checkSWCapability("rpi_connect"),
                secureBootAvailable: ImageWriterSingleton.checkSWCapability("secure_boot") || ImageWriterSingleton.isSecureBootForcedByCliFlag() || ImageWriterSingleton.getDebugForceSecureBoot(),
                passwordlessSudoAvailable: ImageWriterSingleton.checkSWCapability("passwordless_sudo"),
                userRequired: ImageWriterSingleton.imageRequiresUser(),
                eulaRequired: ImageWriterSingleton.imageRequiresEula(),
                ccRpiAvailable: ImageWriterSingleton.imageSupportsCcRpi(),
                ifAndFeaturesAvailable: interfaces
            })

            // Clean up incompatible settings from customizationSettings based on OS capabilities
            if (!root.wizardContainer.piConnectAvailable) {
                delete root.wizardContainer.customizationSettings.piConnectEnabled
                root.wizardContainer.piConnectEnabled = false
            }
            // Drop any auth key minted for the previously-selected
            // OS — leaving a stale org credential bound to a fresh
            // image is a leak we'd rather not ship.
            if (typeof ImageWriterSingleton.discardOrgMintedConnectToken === "function")
                ImageWriterSingleton.discardOrgMintedConnectToken()
            if (!root.wizardContainer.secureBootAvailable) {
                delete root.wizardContainer.customizationSettings.secureBootEnabled
                root.wizardContainer.secureBootEnabled = false
            }
            if (!root.wizardContainer.passwordlessSudoAvailable) {
                delete root.wizardContainer.customizationSettings.passwordlessSudo
            }
            // Interface/feature settings are capability-dependent and never
            // persisted, but older versions may have saved them.  Scrub any
            // stale values from persistent storage and from the runtime map
            // so they cannot leak into an image that doesn't advertise the
            // corresponding capability.
            delete root.wizardContainer.customizationSettings.enableI2C
            delete root.wizardContainer.customizationSettings.enableSPI
            delete root.wizardContainer.customizationSettings.enable1Wire
            delete root.wizardContainer.customizationSettings.enableSerial
            delete root.wizardContainer.customizationSettings.enableUsbGadget
            root.wizardContainer.ifI2cEnabled = false
            root.wizardContainer.ifSpiEnabled = false
            root.wizardContainer.if1WireEnabled = false
            root.wizardContainer.ifSerial = "Disabled"
            root.wizardContainer.featUsbGadgetEnabled = false
            ImageWriterSingleton.removePersistedCustomisationSetting("enableI2C")
            ImageWriterSingleton.removePersistedCustomisationSetting("enableSPI")
            ImageWriterSingleton.removePersistedCustomisationSetting("enable1Wire")
            ImageWriterSingleton.removePersistedCustomisationSetting("enableSerial")
            ImageWriterSingleton.removePersistedCustomisationSetting("enableUsbGadget")

            if (fromMouse) {
                Qt.callLater(function() { _highlightMatchingEntryInCurrentView(model) })
            }
            return true
        }
        return false
    }
    

    function isOSsublist(model) {
        // Properly handle undefined/null values
        var jsonType = typeof(model.subitems_json)
        var jsonNotEmpty = model.subitems_json !== ""
        var hasSubitemsJson = (jsonType == "string" && jsonNotEmpty)
        
        var urlType = typeof(model.subitems_url)
        var urlNotEmpty = model.subitems_url !== ""
        var urlNotBack = model.subitems_url !== "internal://back"
        var hasSubitemsUrl = (urlType == "string" && urlNotEmpty && urlNotBack)
        
        var isSublist = hasSubitemsJson || hasSubitemsUrl
        
        return isSublist
    }
    
    // Add or reuse sublist page and return its ListModel
    function newSublist() {
        if (osswipeview.currentIndex === (osswipeview.count - 1)) {
            var newlist = suboslist.createObject(osswipeview)
            osswipeview.addItem(newlist)
            // Rebuild focus order to include the new sublist
            root.rebuildFocusOrder()
        }
        var m = osswipeview.itemAt(osswipeview.currentIndex+1).model
        if (m.count > 1) {
            m.remove(1, m.count - 1)
        }
        return m
    }

    // Populate given ListModel from a model's subitems_json, flattening nested items
    function populateSublistInto(listModel, model) {
        if (typeof(model.subitems_json) !== "string" || model.subitems_json === "") {
            return
        }
        var subitems = []
        try {
            subitems = JSON.parse(model.subitems_json)
        } catch (e) {
            console.log("Failed to parse subitems_json:", e)
            return
        }
        for (var i in subitems) {
            var entry = subitems[i]
            if (entry && typeof(entry) === "object") {
                if ("subitems" in entry) {
                    entry["subitems_json"] = JSON.stringify(entry["subitems"])
                    delete entry["subitems"]
                }
                // Propagate init_format from parent when missing so customization remains available
                if (typeof(entry.init_format) === "undefined" && typeof(model.init_format) === "string" && model.init_format !== "") {
                    entry.init_format = model.init_format
                }
                if (typeof(entry.icon) === "string" && entry.icon.indexOf("icons/") === 0) {
                    entry.icon = "../" + entry.icon
                }
                // Ensure role types remain consistent across the ListModel
                entry.url = String(entry.url || "")
                entry.icon = String(entry.icon || "")
                entry.subitems_url = String(entry.subitems_url || "")
                entry.website = String(entry.website || "")
                entry.eula_url = String(entry.eula_url || "")
                entry.tooltip = String(entry.tooltip || "")

                if (typeof entry.capabilities === "string") {
                    // keep it
                } else if (Array.isArray(entry.capabilities)) {
                    entry.capabilities = JSON.stringify(entry.capabilities);
                } else if (entry.capabilities && typeof entry.capabilities.length === "number") {
                    // QVariantList-looking object
                    entry.capabilities = JSON.stringify(Array.prototype.slice.call(entry.capabilities));
                } else {
                    entry.capabilities = "[]";
                }

                listModel.append(entry)
            }
        }
    }
    
    // Called when OS list data is ready from network
    function onOsListPreparedHandler() {
        if (!root || !root.osmodel) {
            return
        }
        // Always reload to reflect cache status changes and updates from backend
        var osSuccess = root.osmodel.reload()
        if ((!osSuccess || root.osmodel.rowCount() === 0)
                && wizardContainer && wizardContainer.selectedOsId !== "") {
            ImageWriterSingleton.setSrc("")
            root.recordOsChoice("", "", {})
        }
        if (osSuccess && !modelLoaded) {
            modelLoaded = true
            var o = JSON.parse(ImageWriterSingleton.getFilteredOSlist())
            if ("imager" in o) {
                var imager = o["imager"]
                if (ImageWriterSingleton.getBoolSetting("check_version") && "latest_version" in imager && "url" in imager) {
                    if (!ImageWriterSingleton.isEmbeddedMode() && ImageWriterSingleton.isVersionNewer(imager["latest_version"])) {
                        root.updatePopupRequested(imager["url"], imager["latest_version"])
                    }
                }
                if ("default_os" in imager) {
                    selectNamedOS(imager["default_os"], root.osmodel)
                }
                if (ImageWriterSingleton.isEmbeddedMode()) {
                    if ("embedded_default_os" in imager) {
                        selectNamedOS(imager["embedded_default_os"], root.osmodel)
                    }
                    if ("embedded_default_destination" in imager) {
                        root.defaultEmbeddedDriveRequested(imager["embedded_default_destination"])
                    }
                }
            }
        }
    }
    
    function selectNamedOS(osName, model) {
        for (var i = 0; i < model.rowCount(); i++) {
            var entry = model.get(i)
            if (entry && entry.name === osName) {
                selectOSitem(entry)
                break
            }
        }
    }
} 
