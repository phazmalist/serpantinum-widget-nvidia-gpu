import QtQuick
import QtQuick.Layouts
import qs.sdk

Widget {
    id: root

    property bool sineWave: true
    property real lineThickness: 8
    property real updatesPerMinute: 30
    property int utilization: -1
    property int temperature: -1
    property int memoryUsed: -1
    property int memoryTotal: -1
    property real animatedUsage: utilizationRatio
    property real wavePhase: 0
    property bool checking: false
    property string status: ""
    property string loggedError: ""
    property var history: []

    readonly property string face: variant || "default"
    readonly property bool isCircle: face === "circle"
    readonly property bool isGraph: face === "graph"
    readonly property bool hasExec: !!(plugin && plugin.permissions.has("exec"))
    readonly property real utilizationRatio: utilization >= 0 ? Math.max(0, Math.min(1, utilization / 100)) : 0
    readonly property real memoryRatio: memoryTotal > 0 ? Math.max(0, Math.min(1, memoryUsed / memoryTotal)) : 0
    readonly property color accent: plugin ? plugin.theme.mauve : "#cba6f7"
    readonly property real average: history.length > 0
        ? history.reduce((total, value) => total + Number(value || 0), 0) / history.length
        : 0
    readonly property real peak: history.length > 0
        ? history.reduce((current, value) => Math.max(current, Number(value || 0)), 0)
        : 0

    minWidth: isCircle ? 90 : 100
    minHeight: isCircle ? 90 : 70
    maxWidth: isCircle ? 600 : 600
    maxHeight: isCircle ? 600 : 400
    minAspect: isCircle ? 0.5 : 0.6
    maxAspect: isCircle ? 2.0 : 3.0

    Behavior on animatedUsage {
        enabled: root.visible && !root.previewMode
        NumberAnimation { duration: 800; easing.type: Easing.OutQuint }
    }

    function s(value) {
        return plugin ? plugin.s(value) : value;
    }

    function t(key, fallback) {
        return (plugin && typeof plugin.t === "function") ? plugin.t(key, fallback) : fallback;
    }

    function formatUsage(value) {
        return value >= 0 ? Math.round(value) + "%" : "—";
    }

    function formatMemory(value) {
        return value >= 0 ? (value / 1024).toFixed(1) + "G" : "—";
    }

    function recordError(message, detail) {
        status = message;
        if (loggedError !== message) {
            if (detail) plugin.log.warn(detail);
            loggedError = message;
        }
    }

    function sample() {
        if (checking || previewMode || !visible) return;
        if (!hasExec) {
            status = t("err_exec", "Run commands permission is required.");
            return;
        }

        checking = true;
        const accepted = plugin.exec(
            ["nvidia-smi", "--id=0", "--query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total",
             "--format=csv,noheader,nounits"],
            function (exitCode, stdout, stderr) {
                root.checking = false;
                if (root.previewMode) return;
                if (exitCode !== 0) {
                    root.utilization = -1;
                    root.temperature = -1;
                    root.memoryUsed = -1;
                    root.memoryTotal = -1;
                    root.history = [];
                    root.recordError(
                        root.t("err_unavailable", "nvidia-smi is unavailable."),
                        "nvidia-smi query failed (exit " + exitCode + "): " + stderr.trim()
                    );
                    return;
                }

                const firstLine = stdout.trim().split(/\r?\n/)[0];
                const fields = firstLine.split(",");
                const values = fields.map(field => Number(field.trim()));
                if (values.length < 4 || values.some(value => !Number.isFinite(value)) ||
                    values[0] < 0 || values[0] > 100 || values[1] < 0 || values[2] < 0 || values[3] <= 0) {
                    root.utilization = -1;
                    root.temperature = -1;
                    root.memoryUsed = -1;
                    root.memoryTotal = -1;
                    root.history = [];
                    root.recordError(
                        root.t("err_bad_data", "nvidia-smi returned unavailable GPU data."),
                        "Unexpected nvidia-smi output: " + firstLine
                    );
                    return;
                }

                root.utilization = values[0];
                root.temperature = values[1];
                root.memoryUsed = values[2];
                root.memoryTotal = values[3];
                root.history = root.history.concat([values[0]]).slice(-60);
                root.status = "";
                root.loggedError = "";
            }
        );

        if (!accepted) {
            checking = false;
            status = t("err_exec", "Run commands permission is required.");
        }
    }

    function seedPreview() {
        utilization = 42;
        temperature = 54;
        memoryUsed = 3072;
        memoryTotal = 8192;
        status = "";
        let samples = [];
        for (let i = 0; i < 60; i++)
            samples.push(Math.max(0, Math.min(100, 42 + Math.sin(i * 0.22) * 25 + Math.cos(i * 0.47) * 9)));
        history = samples;
    }

    Timer {
        interval: Math.max(1000, Math.round(60000 / Math.max(1, root.updatesPerMinute)))
        running: root.visible && !root.previewMode
        repeat: true
        triggeredOnStart: true
        onTriggered: root.sample()
    }

    Timer {
        interval: 80
        running: root.visible && !root.previewMode &&
            ((root.isCircle && root.sineWave) || !root.isCircle && !root.isGraph)
        repeat: true
        onTriggered: {
            root.wavePhase += 0.18;
        }
    }

    Loader {
        anchors.fill: parent
        sourceComponent: root.isCircle ? circleFace : (root.isGraph ? graphFace : cardFace)
    }

    Component {
        id: cardFace

        PluginCard {
            anchors.fill: parent
            baseColor: plugin.theme.surface0
            clip: true

            Canvas {
                id: fillCanvas
                anchors.fill: parent
                antialiasing: true

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    const ratio = Math.max(0, Math.min(1, root.animatedUsage));
                    if (ratio <= 0) return;
                    const baseY = height * (1 - ratio);
                    const amplitude = root.s(5) * Math.sin(ratio * Math.PI);
                    ctx.beginPath();
                    ctx.moveTo(0, height);
                    ctx.lineTo(0, baseY);
                    for (let x = 0; x <= width; x += root.s(3)) {
                        const y = baseY + Math.sin(x / Math.max(1, width) * Math.PI * 2 + root.wavePhase) * amplitude;
                        ctx.lineTo(x, y);
                    }
                    ctx.lineTo(width, height);
                    ctx.closePath();
                    ctx.fillStyle = Qt.alpha(root.accent, 0.32);
                    ctx.fill();
                }

                Connections {
                    target: root
                    function onWavePhaseChanged() { fillCanvas.requestPaint(); }
                    function onAnimatedUsageChanged() { fillCanvas.requestPaint(); }
                }
            }

            Item {
                anchors.fill: parent
                anchors.margins: root.s(root.height < root.s(100) || root.width < root.s(140) ? 10 : 12)

                Rectangle {
                    id: cardIcon
                    anchors.top: parent.top
                    anchors.left: parent.left
                    width: root.s(root.height < root.s(100) || root.width < root.s(140) ? 26 : 28)
                    height: width
                    radius: Math.min(width / 2, root.s(plugin.theme.borderRadius))
                    color: Qt.alpha(plugin.theme.surface1, 0.6)

                    PluginIcon {
                        anchors.centerIn: parent
                        text: "󰢮"
                        color: plugin.theme.subtext0
                        font.pixelSize: root.s(root.height < root.s(100) ? 14 : 16)
                    }
                }

                RowLayout {
                    anchors.verticalCenter: cardIcon.verticalCenter
                    anchors.right: parent.right
                    spacing: root.s(4)

                    PluginText {
                        visible: root.temperature >= 0
                        text: root.temperature >= 0 ? root.temperature + "°" : ""
                        color: plugin.theme.subtext0
                        font.pixelSize: root.s(root.height < root.s(100) ? 10 : 11)
                        font.weight: Font.DemiBold
                    }

                    PluginText {
                        text: root.t("widget_name", "GPU")
                        color: plugin.theme.subtext0
                        font.pixelSize: root.s(root.height < root.s(100) ? 10.5 : 13)
                        font.weight: Font.DemiBold
                    }
                }

                PluginText {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: root.s(1)
                    width: parent.width * 0.68
                    text: root.status !== "" ? root.status :
                        "VRAM " + root.formatMemory(root.memoryUsed) + " / " + root.formatMemory(root.memoryTotal)
                    color: root.status !== "" ? plugin.theme.peach : plugin.theme.subtext0
                    font.pixelSize: root.s(root.height < root.s(100) || root.width < root.s(140) ? 9 : 10.5)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                PluginText {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    text: root.formatUsage(root.utilization)
                    font.pixelSize: root.s(root.height < root.s(100) || root.width < root.s(140) ? 18 : 24)
                    font.weight: Font.Black
                }
            }
        }
    }

    Component {
        id: circleFace

        Item {
            anchors.fill: parent

            Canvas {
                id: gaugeCanvas
                anchors.fill: parent
                antialiasing: true

                function drawProgress(ctx, cx, cy, radius, ratio, strokeWidth, phase) {
                    const start = -Math.PI / 2;
                    const end = start + Math.PI * 2 * Math.max(0, Math.min(1, ratio));
                    const steps = Math.max(2, Math.ceil((end - start) * 24));
                    ctx.beginPath();
                    for (let i = 0; i <= steps; i++) {
                        const angle = start + (end - start) * i / steps;
                        const wobble = root.sineWave ? Math.sin(angle * 5 + phase) * strokeWidth * 0.32 : 0;
                        const r = radius + wobble;
                        const x = cx + Math.cos(angle) * r;
                        const y = cy + Math.sin(angle) * r;
                        if (i === 0) ctx.moveTo(x, y);
                        else ctx.lineTo(x, y);
                    }
                    ctx.strokeStyle = root.accent;
                    ctx.lineWidth = strokeWidth;
                    ctx.lineCap = "round";
                    ctx.stroke();
                }

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    const diameter = Math.min(width, height);
                    const stroke = diameter * Math.max(3, Math.min(16, root.lineThickness)) / root.s(130);
                    const cx = width / 2;
                    const cy = height / 2;
                    const radius = diameter / 2 - stroke / 2;

                    ctx.beginPath();
                    ctx.arc(cx, cy + root.s(1.5), radius, 0, Math.PI * 2);
                    ctx.strokeStyle = Qt.rgba(0, 0, 0, 0.25);
                    ctx.lineWidth = stroke + root.s(1);
                    ctx.stroke();
                    ctx.beginPath();
                    ctx.arc(cx, cy, radius, 0, Math.PI * 2);
                    ctx.strokeStyle = plugin.theme.surface0;
                    ctx.lineWidth = stroke;
                    ctx.stroke();
                    drawProgress(ctx, cx, cy, radius, root.animatedUsage, stroke, root.wavePhase);
                }

                Connections {
                    target: root
                    function onUtilizationChanged() { gaugeCanvas.requestPaint(); }
                    function onAnimatedUsageChanged() { gaugeCanvas.requestPaint(); }
                    function onLineThicknessChanged() { gaugeCanvas.requestPaint(); }
                    function onSineWaveChanged() { gaugeCanvas.requestPaint(); }
                    function onWavePhaseChanged() { gaugeCanvas.requestPaint(); }
                }
            }

            Column {
                anchors.centerIn: parent
                spacing: root.s(2)

                PluginIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: Math.min(root.width, root.height) >= root.s(72)
                    text: "󰢮"
                    color: plugin.theme.subtext0
                    font.pixelSize: Math.round(Math.min(root.width, root.height) * 0.16)
                }

                PluginText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.formatUsage(root.utilization)
                    font.pixelSize: Math.round(Math.min(root.width, root.height) *
                        (Math.min(root.width, root.height) < root.s(110) ? 0.2 : 0.22))
                    font.weight: Font.Black
                }

                PluginText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: Math.min(root.width, root.height) >= root.s(96)
                    text: root.t("widget_name", "GPU")
                    color: plugin.theme.subtext0
                    font.pixelSize: Math.round(Math.min(root.width, root.height) * 0.095)
                    font.weight: Font.DemiBold
                }

                PluginText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: root.width * 0.78
                    visible: Math.min(root.width, root.height) >= root.s(125)
                    text: root.status !== "" ? root.status :
                        (root.temperature >= 0 ? root.temperature + "°" : "—") +
                        "  ·  " + root.formatMemory(root.memoryUsed) + "/" + root.formatMemory(root.memoryTotal)
                    color: root.status !== "" ? plugin.theme.peach : plugin.theme.subtext0
                    font.pixelSize: root.s(9)
                    elide: Text.ElideRight
                }
            }
        }
    }

    Component {
        id: graphFace

        PluginCard {
            anchors.fill: parent
            baseColor: plugin.theme.surface0
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.s(root.height < root.s(100) || root.width < root.s(140) ? 10 : 12)
                spacing: root.s(5)

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: root.s(1)

                    PluginText {
                        Layout.fillWidth: true
                        text: root.t("widget_name", "GPU")
                        color: plugin.theme.subtext0
                        font.pixelSize: root.s(13)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    PluginText {
                        Layout.fillWidth: true
                        text: root.formatUsage(root.utilization)
                        font.pixelSize: root.s(root.height < root.s(115) ? 18 : 24)
                        font.weight: Font.Black
                    }

                    PluginText {
                        Layout.fillWidth: true
                        visible: root.height >= root.s(115)
                        text: root.status !== "" ? root.status :
                            (root.temperature >= 0 ? root.temperature + "°" : "—") +
                            "    VRAM " + root.formatMemory(root.memoryUsed) + "/" + root.formatMemory(root.memoryTotal)
                        color: root.status !== "" ? plugin.theme.peach : plugin.theme.subtext0
                        font.pixelSize: root.s(9)
                        elide: Text.ElideRight
                    }
                }

                Canvas {
                    id: graphCanvas
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    antialiasing: true

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        if (root.history.length < 2) return;
                        ctx.beginPath();
                        for (let i = 0; i < root.history.length; i++) {
                            const x = width * i / Math.max(1, root.history.length - 1);
                            const value = Math.max(0, Math.min(100, Number(root.history[i]) || 0)) / 100;
                            const y = height - value * (height - root.s(4)) - root.s(2);
                            if (i === 0) ctx.moveTo(x, y);
                            else ctx.lineTo(x, y);
                        }
                        ctx.strokeStyle = root.accent;
                        ctx.lineWidth = root.s(2.5);
                        ctx.lineCap = "round";
                        ctx.lineJoin = "round";
                        ctx.stroke();
                    }

                    Connections {
                        target: root
                        function onHistoryChanged() { graphCanvas.requestPaint(); }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: root.height >= root.s(115)
                    spacing: root.s(6)

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.s(22)
                        radius: Math.min(height / 2, root.s(plugin.theme.borderRadius))
                        color: Qt.alpha(plugin.theme.surface1, 0.6)

                        PluginText {
                            anchors.centerIn: parent
                            text: root.t("avg", "Avg") + "  " + Math.round(root.average) + "%"
                            color: plugin.theme.subtext0
                            font.pixelSize: root.s(10)
                            font.weight: Font.DemiBold
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.s(22)
                        radius: Math.min(height / 2, root.s(plugin.theme.borderRadius))
                        color: Qt.alpha(plugin.theme.surface1, 0.6)

                        PluginText {
                            anchors.centerIn: parent
                            text: root.t("peak", "Peak") + "  " + Math.round(root.peak) + "%"
                            color: plugin.theme.subtext0
                            font.pixelSize: root.s(10)
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
        }
    }

    Component.onCompleted: if (previewMode) seedPreview()
    onPreviewModeChanged: {
        if (previewMode) {
            seedPreview();
        } else {
            history = [];
            utilization = -1;
            temperature = -1;
            memoryUsed = -1;
            memoryTotal = -1;
        }
    }
}
