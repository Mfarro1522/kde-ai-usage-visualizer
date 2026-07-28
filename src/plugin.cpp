// QML plugin: registers Provider / ProviderRegistry so `import io.github.mfarro1522.aiusage` works.
#include "provider.h"
#include "providerregistry.h"
#include "httpprovider.h"
#include "zaiprovider.h"
#include "minimaxprovider.h"

#include <QQmlExtensionPlugin>
#include <QQmlEngine>
#include <QtQml>

class AiusageQmlPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        Q_ASSERT(QLatin1String(uri) == QLatin1String("io.github.mfarro1522.aiusage"));

        qRegisterMetaType<UsageLimit>("UsageLimit");
        qRegisterMetaType<UsageSnapshot>("UsageSnapshot");
        qRegisterMetaType<QList<UsageLimit>>("QList<UsageLimit>");
        qRegisterMetaType<QList<Provider *>>("QList<Provider*>");

        qmlRegisterUncreatableType<Provider>(uri, 1, 0, "Provider",
            QStringLiteral("Provider instances come from ProviderRegistry.providers"));

        // One registry per process (plasmoid engine). Settings is another process
        // and syncs only via QSettings — providers reload enable flags from disk.
        qmlRegisterSingletonType<ProviderRegistry>(uri, 1, 0, "ProviderRegistry",
            [](QQmlEngine *engine, QJSEngine *) -> QObject * {
                static ProviderRegistry *shared = nullptr;
                if (!shared)
                    shared = new ProviderRegistry();
                engine->setObjectOwnership(shared, QQmlEngine::CppOwnership);
                return shared;
            });
    }
};

#include "plugin.moc"
