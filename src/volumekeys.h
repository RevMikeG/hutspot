// Foreground-only volume keys, managed by Sailfish resource policy. License: MIT
#pragma once
#include <QObject>
#include <QCoreApplication>
#include <QGuiApplication>
#include <QKeyEvent>
#include <policy/resource-set.h>
#include <policy/resources.h>

class VolumeKeys : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY changed)
    Q_PROPERTY(bool acquired READ acquired NOTIFY changed)
public:
    explicit VolumeKeys(QObject *parent = nullptr) : QObject(parent) {
        QCoreApplication::instance()->installEventFilter(this);
    }
    ~VolumeKeys() override {
        if (QCoreApplication::instance()) QCoreApplication::instance()->removeEventFilter(this);
        clear();
    }
    bool enabled() const { return m_enabled; }
    bool acquired() const { return m_acquired; }
    void setEnabled(bool enabled) {
        if (m_enabled == enabled) return;
        m_enabled = enabled;
        if (!enabled) {
            clear();
            emit changed();
            return;
        }
        m_set = new ResourcePolicy::ResourceSet("player", this);
        m_set->setAlwaysReply();
        m_set->addResourceObject(new ResourcePolicy::ScaleButtonResource);
        auto *set = m_set;
        connect(set, &ResourcePolicy::ResourceSet::resourcesGranted, this, [this, set]() {
            if (m_set == set && m_enabled) {
                m_acquired = true;
                emit changed();
            }
        });
        auto revoked = [this, set]() {
            if (m_set == set && m_acquired) {
                m_acquired = false;
                emit changed();
            }
        };
        connect(set, &ResourcePolicy::ResourceSet::lostResources, this, revoked);
        connect(set, &ResourcePolicy::ResourceSet::resourcesDenied, this, revoked);
        connect(set, &ResourcePolicy::ResourceSet::resourcesReleasedByManager, this, revoked);
        if (!set->acquire()) clear();
        emit changed();
    }

signals:
    void changed();
    void adjustmentRequested(int delta);

protected:
    bool eventFilter(QObject *object, QEvent *event) override {
        if (!m_enabled || !m_acquired ||
                QGuiApplication::applicationState() != Qt::ApplicationActive ||
                (event->type() != QEvent::KeyPress && event->type() != QEvent::KeyRelease))
            return QObject::eventFilter(object, event);
        auto *key = static_cast<QKeyEvent *>(event);
        if (key->key() != Qt::Key_VolumeUp && key->key() != Qt::Key_VolumeDown)
            return QObject::eventFilter(object, event);
        if (event->type() == QEvent::KeyPress)
            emit adjustmentRequested(key->key() == Qt::Key_VolumeUp ? 5 : -5);
        event->accept();
        return true;
    }

private:
    void clear() {
        m_acquired = false;
        if (m_set) {
            auto *set = m_set;
            m_set = nullptr;
            set->release();
            set->deleteLater();
        }
    }
    ResourcePolicy::ResourceSet *m_set = nullptr;
    bool m_enabled = false;
    bool m_acquired = false;
};
