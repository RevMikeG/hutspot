#pragma once
#include <QObject>
#include <policy/resource-set.h>
#include <policy/audio-resource.h>

// Associates Sailfish's player resource with the separately running Soloist process.
class SoloistAudioResource : public QObject {
    Q_OBJECT
public:
    explicit SoloistAudioResource(QObject *parent = nullptr) : QObject(parent) {}
    Q_INVOKABLE void setActive(bool active, int pid) {
        if (!active || pid <= 0) {
            clear();
            return;
        }
        if (m_set && m_pid == pid) return;
        clear();
        m_pid = pid;
        m_set = new ResourcePolicy::ResourceSet("player", this);
        m_set->setAlwaysReply();
        m_set->setAutoRelease();
        auto *audio = new ResourcePolicy::AudioResource("player");
        audio->setProcessID(static_cast<quint32>(pid));
        audio->setStreamTag("media.name", "Spotify");
        m_set->addResourceObject(audio);
        connect(m_set, &ResourcePolicy::ResourceSet::lostResources, this, &SoloistAudioResource::handleInterruption);
        connect(m_set, &ResourcePolicy::ResourceSet::resourcesDenied, this, &SoloistAudioResource::handleInterruption);
        connect(m_set, &ResourcePolicy::ResourceSet::resourcesReleasedByManager, this, &SoloistAudioResource::handleInterruption);
        if (!m_set->acquire() && m_set) {
            clear();
            emit interrupted();
        }
    }
signals:
    void interrupted();
private:
    void clear() {
        if (m_set) {
            m_set->release();
            m_set->deleteLater();
            m_set = nullptr;
        }
        m_pid = 0;
    }
    void handleInterruption() {
        if (!m_set || sender() != m_set) return;
        clear();
        emit interrupted();
    }
    ResourcePolicy::ResourceSet *m_set = nullptr;
    int m_pid = 0;
};
