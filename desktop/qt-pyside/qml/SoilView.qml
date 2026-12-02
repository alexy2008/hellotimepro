pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects

Item {
    id: soil
    property bool opened: false
    property bool windy: false
    property bool near: false
    property real progress: .35
    property real depth: .85
    property real bloom: 1
    property string tag: ""
    property real horizon: .43
    property color leaf: T.dark ? "#57e389" : "#26a269"
    property color seed: T.dark ? "#e6cfac" : "#76553a"
    readonly property real ground: height * horizon
    readonly property real seedY: ground + (height - ground) * depth
    readonly property real unit: Math.max(.4, Math.min(width / 230, height / 112, 2.4))
    readonly property real cx: width / 2
    readonly property real sway: windy && !T.s.reduced ? 4 : 0
    clip: true
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop {
                position: 0
                color: T.dark ? "#283240" : "#dbe7f0"
            }
            GradientStop {
                position: 1
                color: T.dark ? "#56524c" : "#f2f0ea"
            }
        }
    }
    Rectangle {
        visible: soil.near
        width: soil.width * .42
        height: soil.height * .13
        x: soil.cx - width / 2
        y: soil.ground - height * .55
        radius: width / 2
        color: "#efbd67"
        opacity: .55
        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 1
            blurMax: 24
        }
    }
    Repeater {
        model: 4
        Shape {
            id: band
            required property int index
            property real bandTop: soil.ground + (soil.height - soil.ground) * [0, .27, .53, .77][index]
            width: soil.width
            height: soil.height
            ShapePath {
                fillColor: (T.dark ? ["#5e432c", "#503926", "#432f20", "#37271b"] : ["#cdab8f", "#bf9a78", "#b08865", "#9c7652"])[band.index]
                strokeColor: "transparent"
                PathSvg {
                    path: "M0 " + band.bandTop + " q " + soil.width * .25 + " -4 " + soil.width * .5 + " 0 t " + soil.width * .5 + " 0 V " + soil.height + " H0 Z"
                }
            }
        }
    }
    Image {
        x: 0
        y: soil.ground
        width: soil.width
        height: soil.height - y
        source: "icons/grain.svg"
        fillMode: Image.Tile
        opacity: T.dark ? .33 : .44
    }
    Shape {
        y: soil.ground
        width: soil.width
        height: 12
        ShapePath {
            fillColor: "transparent"
            strokeColor: soil.leaf
            strokeWidth: soil.unit
            PathSvg {
                path: "M0 0 Q " + soil.width * .25 + " -4 " + soil.cx + " 0 T " + soil.width + " 0"
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeWidth: soil.unit
            strokeColor: soil.near ? "#e4bb75" : "transparent"
            PathSvg {
                path: "M " + (soil.cx - 12 * soil.unit) + " 0 l 6 3 6 -4 4 4 8 -2"
            }
        }
    }
    Repeater {
        model: [.12, .30, .71, .88]
        Shape {
            required property real modelData
            x: soil.width * modelData
            y: soil.ground - 1
            scale: soil.unit
            ShapePath {
                fillColor: "transparent"
                strokeColor: soil.leaf
                strokeWidth: 1.3
                PathSvg {
                    path: "M0 0 l-3 -5 M0 0 l1 -7 M0 0 l4 -4"
                }
            }
        }
    }
    Shape {
        x: soil.cx
        y: soil.seedY
        scale: soil.unit
        ShapePath {
            fillColor: "transparent"
            strokeColor: "#87684e"
            strokeWidth: 1.2
            PathSvg {
                path: "M0 1 Q -2 9 -11 14 M0 2 Q 7 9 8 14"
            }
        }
    }
    Item {
        id: stem
        x: soil.cx
        y: soil.seedY
        readonly property real length: (soil.seedY - soil.ground) * (soil.opened ? 1 : Math.max(.025, Math.min(.98, soil.progress)))
        rotation: soil.opened ? 0 : movement.angle
        Shape {
            ShapePath {
                strokeColor: soil.opened ? soil.leaf : "#c7c580"
                strokeWidth: 2.4 * soil.unit
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathSvg {
                    path: "M0 0 C -6 " + (-stem.length * .3) + " 6 " + (-stem.length * .7) + " 0 " + (-stem.length) + (soil.opened ? "" : " q 2 -3 5 -2")
                }
            }
        }
    }
    Shape {
        x: soil.cx
        y: soil.seedY
        scale: soil.unit
        rotation: -18
        ShapePath {
            fillColor: soil.seed
            strokeColor: "#8f6b49"
            strokeWidth: 1
            PathSvg {
                path: "M -7 0 A 7 4.6 0 1 0 7 0 A 7 4.6 0 1 0 -7 0"
            }
        }
    }
    Item {
        id: plant
        x: soil.cx
        y: soil.ground
        rotation: movement.angle
        visible: soil.opened
        property real length: soil.ground * .62
        transform: Scale {
            xScale: Math.min(1, soil.bloom * 2)
            yScale: Math.min(1, soil.bloom * 1.7)
        }
        Shape {
            ShapePath {
                strokeColor: soil.leaf
                strokeWidth: 2.7 * soil.unit
                fillColor: "transparent"
                PathSvg {
                    path: "M0 0 C -6 " + (-plant.length * .32) + " 5 " + (-plant.length * .7) + " 0 " + (-plant.length)
                }
            }
        }
        Shape {
            y: -plant.length * .43
            scale: soil.unit
            ShapePath {
                fillColor: soil.leaf
                strokeColor: "transparent"
                PathSvg {
                    path: "M0 0 Q10 -15 26 -11 Q16 1 0 0 M0 6 Q-9 -8 -24 -4 Q-14 8 0 6"
                }
            }
        }
        Item {
            y: -plant.length
            scale: soil.unit * Math.max(0, Math.min(1, (soil.bloom - .38) / .62))
            Repeater {
                model: 6
                Item {
                    required property int index
                    rotation: index * 60
                    Shape {
                        ShapePath {
                            fillColor: T.dark ? "#ffbe6f" : "#ffa348"
                            strokeColor: "transparent"
                            PathSvg {
                                path: "M 0 0 C -6 -2 -5 -13 0 -13 C 5 -13 6 -2 0 0"
                            }
                        }
                    }
                }
            }
            Rectangle {
                x: -3.8
                y: -3.8
                width: 7.6
                height: 7.6
                radius: 4
                color: "#f5c211"
            }
        }
    }
    QtObject {
        id: movement
        property real angle: 0
    }
    SequentialAnimation {
        running: soil.sway > 0 && soil.visible
        loops: Animation.Infinite
        NumberAnimation {
            target: movement
            property: "angle"
            to: soil.sway
            duration: soil.near ? 600 : 1300
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: movement
            property: "angle"
            to: -soil.sway
            duration: soil.near ? 680 : 1500
            easing.type: Easing.InOutSine
        }
        onStopped: movement.angle = 0
    }
    Item {
        x: soil.cx + soil.unit * 28
        y: soil.ground - 30
        visible: !!soil.tag
        Rectangle {
            x: 26
            width: 3
            height: 32
            color: "#89674b"
        }
        Rectangle {
            width: 58
            height: 17
            radius: 3
            color: "#debd93"
            border.color: "#886a50"
            Txt {
                anchors.centerIn: parent
                text: soil.tag
                font.pixelSize: 9
                font.bold: true
                color: "#483521"
            }
        }
    }
    Burst {
        id: burst
        x: soil.cx - 1
        y: soil.ground - 1
        width: 2
        height: 2
        tint: "#b68a5c"
    }
    Burst {
        id: pollen
        x: soil.cx
        y: soil.ground * .38
        width: 1
        height: 1
        tint: "#ffbe6f"
    }
    function crumble() {
        burst.burst(28);
    }
    function flower() {
        pollen.burst(24);
    }
}
