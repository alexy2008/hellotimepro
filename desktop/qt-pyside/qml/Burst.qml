import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Particles

Item {
    id: field
    property color tint: T.green
    function burst(count) {
        if (!T.s.reduced)
            emitter.burst(count);
    }
    ParticleSystem {
        id: particles
        anchors.fill: parent
    }
    ImageParticle {
        system: particles
        source: "icons/particle.svg"
        color: field.tint
        alpha: 0.9
        rotationVariation: 180
        rotationVelocityVariation: 100
    }
    Emitter {
        id: emitter
        system: particles
        x: parent.width / 2
        y: parent.height / 2
        emitRate: 0
        lifeSpan: 980
        size: 8
        sizeVariation: 4
        endSize: 1
        velocity: AngleDirection {
            angle: 270
            angleVariation: 78
            magnitude: 100
            magnitudeVariation: 45
        }
        acceleration: PointDirection {
            y: 140
        }
    }
}
