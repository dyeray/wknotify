import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtWebEngine

Item {
    id: app

    required property var desktop
    readonly property string origin: "https://www.wanikani.com"
    readonly property string reviewPath: "/subjects/review"
    property string phase: "idle"
    property bool paused: false
    property bool requested: false
    property bool dismissed: false
    property int attempt: 0
    property int sessionLimit: 10
    property int itemCount: 0
    property string donePath: "/dashboard"
    property string status: ""
    property bool signInForReview: false
    property bool hasRemindedForLogin: false

    function sitePath(url) {
        const match = /^https:\/\/www\.wanikani\.com(\/[^?#]*)?(?:[?#].*)?$/.exec(String(url))
        return match ? match[1] || "/" : ""
    }

    function openLink(url) {
        if (/^https:\/\/[^/]+\//.test(String(url)))
            Qt.openUrlExternally(url)
    }

    function isDashboard(path) {
        return path === "/" || path === "/dashboard"
    }

    function showSettings() {
        settings.show()
        settings.requestActivate()
    }

    function showCard(activate) {
        if (!card.visible)
            card.show()
        desktop.repaintCard(card)
        if (activate)
            card.requestActivate()
    }

    function signIn(resume) {
        sessionCheck.stop()
        signInForReview = resume || (login.visible && signInForReview)
        const fresh = !login.visible && sitePath(loginView.url) !== "/login"
        login.show()
        if (fresh) {
            login.status = qsTr("Loading WaniKani sign-in…")
            loginView.url = origin + "/login"
        }
        login.requestActivate()
    }

    function startReview(manual) {
        if (login.visible) {
            if (manual) {
                signInForReview = true
                login.requestActivate()
            }
            return
        }

        if (phase === "ready") {
            if (manual || (app.desktop.anchored && !card.visible))
                showCard(manual)
            else if (!card.visible)
                app.desktop.remind(qsTr("Resume your WaniKani review."), "review", preferences.soundEnabled)
            return
        }

        if (phase === "loading" && manual) {
            requested = true
            dismissed = false
            showCard(true)
            return
        }
        if (phase === "loading" || (!manual && phase === "sign-in" && hasRemindedForLogin))
            return

        requested = manual
        dismissed = false
        attempt++
        sessionLimit = Math.min(1000, Math.max(1, preferences.batchSize))
        phase = "loading"
        status = ""
        if (manual)
            showCard(true)
        if (sitePath(review.url) === reviewPath)
            review.reload()
        else
            review.url = origin + reviewPath
        loadTimeout.restart()
    }

    function fail(message) {
        attempt++
        loadTimeout.stop()
        prepare.stop()
        phase = "error"
        status = message
        if (!requested)
            card.hide()
    }

    function reviewRoute(path) {
        if (phase !== "loading" && phase !== "ready")
            return

        if (path === "/login") {
            attempt++
            loadTimeout.stop()
            prepare.stop()
            desktop.signedInChanged(false)
            phase = "sign-in"
            card.hide()
            if (requested) {
                signIn(true)
            } else if (!dismissed && !hasRemindedForLogin) {
                hasRemindedForLogin = true
                app.desktop.remind(qsTr("Sign in to start scheduled reviews."), "login", preferences.soundEnabled)
            }
        } else if (isDashboard(path) || (phase === "ready" && path === donePath)) {
            desktop.signedInChanged(true)
            const finished = phase === "ready"
            attempt++
            loadTimeout.stop()
            prepare.stop()
            phase = "idle"
            status = finished ? qsTr("Review session ended.") : qsTr("No reviews are due.")
            if (finished || !requested)
                card.hide()
        } else if (path !== reviewPath) {
            fail(qsTr("WaniKani opened an unexpected page."))
        }
    }

    Settings {
        id: preferences
        property int minutes: 60
        property int batchSize: 10
        property bool soundEnabled: true
        property bool retryEnabled: false

        onRetryEnabledChanged: {
            if (app.phase === "ready" && app.sitePath(review.url) === app.reviewPath)
                review.runJavaScript("setReviewRetry(" + retryEnabled + ")")
        }

        onMinutesChanged: app.desktop.schedule(minutes, app.paused)
    }

    onPausedChanged: app.desktop.schedule(preferences.minutes, paused)

    WebEngineProfilePrototype {
        id: wanikaniProfile
        storageName: "wanikani"
        persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
    }

    // Check the restored session without starting a review or showing a window.
    WebEngineView {
        id: sessionCheck
        visible: false
        onNavigationRequested: (request) => {
            if (request.isMainFrame && !app.sitePath(request.url))
                request.reject()
        }
        onLoadingChanged: (info) => {
            if (info.status !== WebEngineLoadingInfo.LoadSucceededStatus ||
                app.attempt !== 0 || login.visible)
                return
            const path = app.sitePath(info.url)
            if (path === "/login" || path === "/dashboard")
                app.desktop.signedInChanged(path === "/dashboard")
        }
    }

    Connections {
        target: app.desktop
        function onReviewRequested() { app.startReview(true) }
        function onSignInRequested() { app.signIn(false) }
        function onPauseRequested() { app.paused = !app.paused }
        function onSettingsRequested() { app.showSettings() }
        function onTimerExpired() {
            // Drop this tick without moving the next scheduled reminder.
            if (!card.visible && !login.visible)
                app.startReview(false)
        }
    }

    Timer {
        id: loadTimeout
        interval: 45000
        onTriggered: app.fail(qsTr("WaniKani took too long to prepare the review."))
    }

    Timer {
        id: prepare
        interval: 200
        onTriggered: {
            const request = app.attempt
            const script = app.desktop.reviewScript
                           + "\ntry { capReview(" + app.sessionLimit + ", " + preferences.retryEnabled + ") } catch { ({ state: 'failed' }) }"
            review.runJavaScript(script, (result) => {
                if (app.attempt !== request || app.phase !== "loading")
                    return
                if (app.sitePath(review.url) !== app.reviewPath)
                    return
                if (!result || result.state === "waiting") {
                    prepare.restart()
                    return
                }
                if (result.state !== "ready" || !Number.isInteger(result.count) ||
                    result.count < 1 || result.count > app.sessionLimit) {
                    app.fail(qsTr("The WaniKani review page could not be prepared."))
                    return
                }
                loadTimeout.stop()
                app.desktop.signedInChanged(true)
                app.itemCount = result.count
                const destination = String(result.done)
                const path = destination.startsWith("/") && !destination.startsWith("//")
                           ? app.sitePath(app.origin + destination) : app.sitePath(destination)
                app.donePath = path || "/dashboard"
                app.phase = "ready"
                if (app.dismissed)
                    return
                if (app.requested || app.desktop.anchored)
                    app.showCard(app.requested)
                else
                    app.desktop.remind(qsTr("%n item(s) ready to review.", "", app.itemCount), "review", preferences.soundEnabled)
            })
        }
    }

    ReviewCard {
        id: card
        anchored: app.desktop.anchored
        heading: app.phase === "ready" ? qsTr("WaniKani reviews · %1 items").arg(app.itemCount)
                                      : qsTr("WaniKani reviews")
        onDismiss: {
            if (app.phase === "loading") {
                app.requested = false
                app.dismissed = true
            }
            hide()
        }

        content: [
            WebEngineView {
                id: review
                audioMuted: !preferences.soundEnabled
                anchors.fill: parent
                visible: card.visible && app.phase === "ready" && app.sitePath(url) === app.reviewPath
                enabled: visible
                onVisibleChanged: if (visible) forceActiveFocus()
                settings.javascriptCanOpenWindows: false
                settings.allowWindowActivationFromJavaScript: false

                onContextMenuRequested: (request) => { request.accepted = true }
                onPermissionRequested: (permission) => { permission.deny() }
                onCertificateError: (error) => { error.rejectCertificate() }
                onNewWindowRequested: (request) => {
                    if (request.userInitiated)
                        app.openLink(request.requestedUrl)
                }
                onNavigationRequested: (request) => {
                    if (!request.isMainFrame)
                        return
                    const path = app.sitePath(request.url)
                    if (path === app.reviewPath || path === "/login" || app.isDashboard(path)
                        || (app.phase === "ready" && path === app.donePath))
                        return
                    request.reject()
                    if (request.navigationType === WebEngineNavigationRequest.LinkClickedNavigation)
                        app.openLink(request.url)
                    else
                        app.fail(qsTr("WaniKani opened an unexpected page."))
                }
                onUrlChanged: {
                    const path = app.sitePath(url)
                    if (path && path !== app.reviewPath)
                        app.reviewRoute(path)
                }
                onLoadingChanged: (info) => {
                    const path = app.sitePath(info.url)
                    if (path === app.reviewPath && app.phase === "ready" &&
                        info.status === WebEngineLoadingInfo.LoadStartedStatus) {
                        app.fail(qsTr("The review page was reloaded. Start a new batch."))
                    } else if (info.status === WebEngineLoadingInfo.LoadSucceededStatus) {
                        if (path === app.reviewPath && app.phase === "loading")
                            prepare.restart()
                        else if (path && path !== app.reviewPath)
                            app.reviewRoute(path)
                    } else if (info.status === WebEngineLoadingInfo.LoadFailedStatus &&
                               app.phase === "loading") {
                        app.fail(qsTr("Could not load WaniKani reviews."))
                    }
                }
                onRenderProcessTerminated: {
                    if (app.phase === "loading" || app.phase === "ready")
                        app.fail(qsTr("The WaniKani page closed unexpectedly."))
                }
            },

            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width - 32, 380)
                visible: !review.visible
                spacing: 16

                BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    running: app.phase === "loading"
                    visible: running
                }

                Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: app.phase === "loading" ? qsTr("Loading WaniKani reviews…") : app.status
                }

                Button {
                    Layout.alignment: Qt.AlignHCenter
                    visible: app.phase === "error"
                    text: qsTr("Try again")
                    onClicked: app.startReview(true)
                }

                Button {
                    Layout.alignment: Qt.AlignHCenter
                    visible: app.phase === "error"
                    text: qsTr("Open WaniKani in browser")
                    onClicked: app.openLink(app.origin + app.reviewPath)
                }
            }
        ]
    }

    ApplicationWindow {
        id: login
        property string status: ""
        title: qsTr("Sign in to www.wanikani.com")
        width: 540
        height: 620
        minimumWidth: 360
        minimumHeight: 420

        WebEngineView {
            id: loginView
            anchors.fill: parent
            visible: app.sitePath(url) === "/login" && login.status === ""
            settings.javascriptCanOpenWindows: false
            settings.allowWindowActivationFromJavaScript: false

            onPermissionRequested: (permission) => { permission.deny() }
            onCertificateError: (error) => { error.rejectCertificate() }
            onNewWindowRequested: (request) => {
                if (request.userInitiated)
                    app.openLink(request.requestedUrl)
            }
            onNavigationRequested: (request) => {
                if (!request.isMainFrame)
                    return
                const path = app.sitePath(request.url)
                if (path === "/login" || app.isDashboard(path) || path === app.reviewPath)
                    return
                request.reject()
                if (!request.hasFormData &&
                    request.navigationType === WebEngineNavigationRequest.LinkClickedNavigation)
                    app.openLink(request.url)
            }
            onUrlChanged: {
                if (!login.visible)
                    return
                const path = app.sitePath(url)
                if (app.isDashboard(path) || path === app.reviewPath) {
                    app.desktop.signedInChanged(true)
                    login.hide()
                    app.hasRemindedForLogin = false
                    if (app.phase === "sign-in")
                        app.phase = "idle"
                    if (app.signInForReview)
                        app.startReview(true)
                }
            }
            onLoadingChanged: (info) => {
                if (info.status === WebEngineLoadingInfo.LoadSucceededStatus)
                    login.status = ""
                else if (info.status === WebEngineLoadingInfo.LoadFailedStatus)
                    login.status = qsTr("Could not load WaniKani sign-in.")
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            visible: !loginView.visible
            Label { text: login.status }
            Button {
                text: qsTr("Reload sign-in")
                Layout.alignment: Qt.AlignHCenter
                onClicked: {
                    if (app.sitePath(loginView.url) === "/login")
                        loginView.reload()
                    else
                        loginView.url = app.origin + "/login"
                }
            }
        }
    }

    ApplicationWindow {
        id: settings
        title: qsTr("wknotify settings")
        width: 400
        height: 430
        minimumWidth: 340
        minimumHeight: 415
        property bool saving: false
        property bool closeAfterSave: false
        property bool startupEnabled: false
        onClosing: (event) => { event.accepted = !saving }
        onVisibleChanged: {
            if (visible) {
                intervalBox.value = preferences.minutes
                batchBox.value = preferences.batchSize
                soundBox.checked = preferences.soundEnabled
                retryBox.checked = preferences.retryEnabled
                startupEnabled = app.desktop.autostart.enabled()
                startupBox.checked = startupEnabled
                startupError.visible = false
            }
        }

        function save(closeAfter) {
            preferences.minutes = intervalBox.value
            preferences.batchSize = batchBox.value
            preferences.soundEnabled = soundBox.checked
            preferences.retryEnabled = retryBox.checked
            startupError.visible = false
            if (startupBox.checked !== startupEnabled) {
                closeAfterSave = closeAfter
                saving = true
                app.desktop.autostart.apply(startupBox.checked)
            } else if (closeAfter) {
                close()
            }
        }

        Connections {
            target: app.desktop.autostart
            function onFinished(success) {
                settings.saving = false
                settings.startupEnabled = app.desktop.autostart.enabled()
                startupBox.checked = settings.startupEnabled
                startupError.visible = !success
                if (success && settings.closeAfterSave)
                    settings.close()
            }
        }

        footer: DialogButtonBox {
            enabled: !settings.saving
            standardButtons: DialogButtonBox.Ok | DialogButtonBox.Apply | DialogButtonBox.Cancel
            onClicked: (button) => {
                if (button.DialogButtonBox.buttonRole === DialogButtonBox.ApplyRole)
                    settings.save(false)
            }
            onAccepted: settings.save(true)
            onRejected: settings.close()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 12
            enabled: !settings.saving

            Label {
                text: qsTr("Review reminders")
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }

            RowLayout {
                Layout.fillWidth: true
                Label {
                    text: qsTr("Interval in minutes")
                    Layout.fillWidth: true
                }
                SpinBox {
                    from: 1
                    to: 1440
                    editable: true
                    id: intervalBox
                    Accessible.name: qsTr("Interval in minutes")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Label {
                    text: qsTr("Items per session")
                    Layout.fillWidth: true
                }
                SpinBox {
                    from: 1
                    to: 1000
                    editable: true
                    id: batchBox
                    Accessible.name: qsTr("Items per session")
                }
            }

            CheckBox {
                id: soundBox
                text: qsTr("Sound enabled")
            }

            CheckBox {
                id: retryBox
                text: qsTr("Allow retrying incorrect answers")
            }

            CheckBox {
                id: startupBox
                visible: Qt.platform.os === "linux"
                text: qsTr("Start wknotify at login")
            }

            Label {
                id: startupError
                visible: false
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: qsTr("Could not change startup. Check your desktop’s autostart permissions.")
            }

            Item { Layout.fillHeight: true }
        }
    }

    Component.onCompleted: {
        // Qt creates the prototype's profile when QML construction completes.
        const profile = wanikaniProfile.instance()
        review.profile = profile
        loginView.profile = profile
        sessionCheck.profile = profile
        sessionCheck.url = origin + "/dashboard"
        app.desktop.anchor(card)
        app.desktop.schedule(preferences.minutes, app.paused)
    }
}
