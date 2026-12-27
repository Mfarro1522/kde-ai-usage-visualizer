#pragma once

#include <QHash>
#include <QObject>
#include <QStringList>
#include <QTranslator>
#include <QVariant>

/// Reads po/<lang>/aiusage.po — the same catalog KDE uses — at startup, so the
/// Windows build needs neither gettext nor a second set of translations.
class Catalog : public QTranslator {
    Q_OBJECT
public:
    using QTranslator::QTranslator;

    bool loadPo(const QString &path);
    int size() const { return int(m_entries.size()); }

    /// Empty when there is no translation. `n` < 0 means no plural.
    QString lookup(const QString &context, const QString &source, qint64 n = -1) const;

    // QTranslator: serves tr() calls in src/*.cpp.
    QString translate(const char *context, const char *source,
                      const char *disambiguation, int n) const override;
    bool isEmpty() const override { return m_entries.isEmpty(); }

private:
    QHash<QString, QStringList> m_entries; // "context\x04msgid" → msgstr[]
};

/// Provides i18n(), i18nc(), i18np() and i18ncp() to QML with KDE semantics. In
/// Plasma those come from KLocalizedContext.
class I18nContext : public QObject {
    Q_OBJECT
public:
    explicit I18nContext(const Catalog *catalog, QObject *parent = nullptr)
        : QObject(parent), m_catalog(catalog) {}

    Q_INVOKABLE QString i18n(const QString &text, const QVariant &a1 = {}, const QVariant &a2 = {},
                             const QVariant &a3 = {}, const QVariant &a4 = {}) const;
    Q_INVOKABLE QString i18nc(const QString &context, const QString &text, const QVariant &a1 = {},
                              const QVariant &a2 = {}, const QVariant &a3 = {},
                              const QVariant &a4 = {}) const;
    Q_INVOKABLE QString i18np(const QString &singular, const QString &plural, const QVariant &n,
                              const QVariant &a2 = {}, const QVariant &a3 = {}) const;
    Q_INVOKABLE QString i18ncp(const QString &context, const QString &singular,
                               const QString &plural, const QVariant &n,
                               const QVariant &a2 = {}, const QVariant &a3 = {}) const;

private:
    const Catalog *m_catalog;
};
