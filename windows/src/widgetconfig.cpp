#include "widgetconfig.h"

#include <QDebug>
#include <QFile>
#include <QMetaProperty>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QSettings>
#include <QXmlStreamReader>

namespace {

const QLatin1String kPagePrefix("cfg_");

QVariant typed(const QVariant &value, const QString &type) {
    if (type == QLatin1String("Bool"))
        return value.toBool();
    if (type == QLatin1String("Int"))
        return value.toInt();
    return value.toString();
}

} // namespace

WidgetConfig::WidgetConfig(const QString &schemaPath, const QString &storePath, QObject *parent)
    : QQmlPropertyMap(this, parent), m_storePath(storePath)
{
    const QSettings stored(storePath, QSettings::IniFormat);
    QFile schema(schemaPath);
    if (!schema.open(QIODevice::ReadOnly))
        qFatal("WidgetConfig: cannot open schema %s", qPrintable(schemaPath));

    QXmlStreamReader xml(&schema);
    QString name, type;
    while (!xml.atEnd()) {
        xml.readNext();
        if (!xml.isStartElement())
            continue;
        if (xml.name() == QLatin1String("entry")) {
            name = xml.attributes().value(QLatin1String("name")).toString();
            type = xml.attributes().value(QLatin1String("type")).toString();
        } else if (xml.name() == QLatin1String("default")) {
            const QString fallback = xml.readElementText();
            insert(name, typed(stored.value(name, fallback), type));
        }
    }
    if (xml.hasError())
        qFatal("WidgetConfig: %s", qPrintable(xml.errorString()));

    // Emitted for assignments made from QML only.
    connect(this, &QQmlPropertyMap::valueChanged, this, [this](const QString &key, const QVariant &v) {
        QSettings(m_storePath, QSettings::IniFormat).setValue(key, v);
    });
}

void WidgetConfig::store(const QString &key, const QVariant &v) {
    if (value(key) == v)
        return;
    insert(key, v);
    QSettings(m_storePath, QSettings::IniFormat).setValue(key, v);
}

QQuickItem *PlasmoidCompat::createConfigPage(const QUrl &url, QQuickItem *parent) {
    QQmlEngine *engine = qmlEngine(parent);
    QQmlComponent component(engine, url);
    QObject *object = component.beginCreate(engine->rootContext());
    auto *page = qobject_cast<QQuickItem *>(object);
    if (!page) {
        qWarning() << "PlasmoidCompat: cannot create" << url << component.errorString();
        delete object;
        return nullptr;
    }

    const QMetaObject *meta = page->metaObject();
    const auto forEachKey = [meta](const auto &fn) {
        for (int i = 0; i < meta->propertyCount(); ++i) {
            const QMetaProperty p = meta->property(i);
            const QString name = QString::fromLatin1(p.name());
            if (name.startsWith(kPagePrefix))
                fn(p, name.mid(kPagePrefix.size()));
        }
    };

    forEachKey([&](const QMetaProperty &p, const QString &key) {
        if (p.isWritable() && m_config->contains(key))
            p.write(page, m_config->value(key));
    });
    page->setParent(parent);
    page->setParentItem(parent);
    component.completeCreate();

    // Only now: controls pass through intermediate values while completing.
    const QMetaMethod slot = metaObject()->method(metaObject()->indexOfSlot("savePage()"));
    forEachKey([&](const QMetaProperty &p, const QString &) {
        if (p.hasNotifySignal())
            connect(page, p.notifySignal(), this, slot);
    });
    QQmlEngine::setObjectOwnership(page, QQmlEngine::JavaScriptOwnership);
    return page;
}

void PlasmoidCompat::savePage() {
    const QObject *page = sender();
    const QMetaObject *meta = page->metaObject();
    for (int i = 0; i < meta->propertyCount(); ++i) {
        const QMetaProperty p = meta->property(i);
        const QString name = QString::fromLatin1(p.name());
        if (!name.startsWith(kPagePrefix))
            continue;
        const QString key = name.mid(kPagePrefix.size());
        QVariant value = p.read(page);
        // `property alias` to a var (ComboBox.currentValue) reads as QJSValue.
        if (value.metaType() == QMetaType::fromType<QJSValue>())
            value = value.value<QJSValue>().toVariant();
        if (value.isValid() && m_config->contains(key))
            m_config->store(key, value);
    }
}
