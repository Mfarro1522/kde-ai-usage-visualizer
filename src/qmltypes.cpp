#include "qmltypes.h"
#include "provider.h"
#include "providerregistry.h"
#include "updatemanager.h"

#include <QQmlEngine>
#include <QtQml>

void registerAiusageQmlTypes(const char *uri) {
    qRegisterMetaType<UsageLimit>("UsageLimit");
    qRegisterMetaType<UsageSnapshot>("UsageSnapshot");
    qRegisterMetaType<QList<UsageLimit>>("QList<UsageLimit>");
    qRegisterMetaType<QList<Provider *>>("QList<Provider*>");

    qmlRegisterUncreatableType<Provider>(uri, 1, 0, "Provider",
        QStringLiteral("Provider instances come from ProviderRegistry.providers"));

    // One registry per process (plasmoid engine / tray app). In Plasma, Settings
    // is another process and syncs only via QSettings — providers reload enable
    // flags from disk.
    qmlRegisterSingletonType<ProviderRegistry>(uri, 1, 0, "ProviderRegistry",
        [](QQmlEngine *engine, QJSEngine *) -> QObject * {
            static ProviderRegistry *shared = nullptr;
            if (!shared)
                shared = new ProviderRegistry();
            engine->setObjectOwnership(shared, QQmlEngine::CppOwnership);
            return shared;
        });

    qmlRegisterSingletonType<UpdateManager>(uri, 1, 0, "UpdateManager",
        [](QQmlEngine *engine, QJSEngine *) -> QObject * {
            static UpdateManager *shared = nullptr;
            if (!shared)
                shared = new UpdateManager();
            engine->setObjectOwnership(shared, QQmlEngine::CppOwnership);
            return shared;
        });
}
