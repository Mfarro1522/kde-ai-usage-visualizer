// QML plugin: registers Provider / ProviderRegistry so `import io.github.mfarro1522.aiusage` works.
// Plasma only — the Windows app links the backend statically and calls
// registerAiusageQmlTypes() itself.
#include "qmltypes.h"

#include <QQmlExtensionPlugin>

class AiusageQmlPlugin : public QQmlExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override {
        Q_ASSERT(QLatin1String(uri) == QLatin1String("io.github.mfarro1522.aiusage"));
        registerAiusageQmlTypes(uri);
    }
};

#include "plugin.moc"
