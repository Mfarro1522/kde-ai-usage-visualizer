#include "catalog.h"

#include <QFile>

namespace {

QString key(const QString &context, const QString &source) {
    return context + QChar(4) + source;
}

/// Contents of the quoted C string in a PO line.
QString unquote(const QString &line) {
    const int first = int(line.indexOf(QLatin1Char('"')));
    const int last = int(line.lastIndexOf(QLatin1Char('"')));
    if (first < 0 || last <= first)
        return {};
    QString out;
    for (int i = first + 1; i < last; ++i) {
        QChar c = line.at(i);
        if (c == QLatin1Char('\\') && i + 1 < last) {
            c = line.at(++i);
            if (c == QLatin1Char('n')) c = QLatin1Char('\n');
            else if (c == QLatin1Char('t')) c = QLatin1Char('\t');
        }
        out += c;
    }
    return out;
}

/// Replace %1..%9 in one pass, so an argument that itself contains "%2" is safe.
QString substitute(const QString &text, const QVariantList &args) {
    QString out;
    for (int i = 0; i < text.size(); ++i) {
        if (text.at(i) == QLatin1Char('%') && i + 1 < text.size()) {
            const int n = text.at(i + 1).digitValue();
            if (n >= 1 && n <= args.size() && args.at(n - 1).isValid()) {
                out += args.at(n - 1).toString();
                ++i;
                continue;
            }
        }
        out += text.at(i);
    }
    return out;
}

} // namespace

bool Catalog::loadPo(const QString &path) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return false;

    QString context, id;
    QStringList strings;
    QString *target = nullptr; // field that continuation lines append to
    QString plural;
    bool fuzzy = false;

    const auto flush = [&]() {
        if (!id.isEmpty() && !fuzzy && !strings.isEmpty() && !strings.first().isEmpty())
            m_entries.insert(key(context, id), strings);
        context.clear();
        id.clear();
        plural.clear();
        strings.clear();
        target = nullptr;
        fuzzy = false;
    };

    for (const QString &raw : QString::fromUtf8(file.readAll()).split(QLatin1Char('\n'))) {
        const QString line = raw.trimmed();
        if (line.isEmpty()) {
            flush();
        } else if (line.startsWith(QLatin1String("#,"))) {
            fuzzy = fuzzy || line.contains(QLatin1String("fuzzy"));
        } else if (line.startsWith(QLatin1Char('#'))) {
            continue; // comment, reference or obsolete entry (#~)
        } else if (line.startsWith(QLatin1String("msgctxt"))) {
            context = unquote(line);
            target = &context;
        } else if (line.startsWith(QLatin1String("msgid_plural"))) {
            plural = unquote(line);
            target = &plural;
        } else if (line.startsWith(QLatin1String("msgid"))) {
            id = unquote(line);
            target = &id;
        } else if (line.startsWith(QLatin1String("msgstr"))) {
            strings.append(unquote(line));
            target = &strings.last();
        } else if (line.startsWith(QLatin1Char('"')) && target) {
            *target += unquote(line);
        }
    }
    flush();
    return !m_entries.isEmpty();
}

QString Catalog::lookup(const QString &context, const QString &source, qint64 n) const {
    const auto it = m_entries.constFind(key(context, source));
    if (it == m_entries.constEnd())
        return {};
    // Plural-Forms: nplurals=2; plural=(n != 1) — true for es and en. A language
    // with other rules needs this to be parsed from the PO header.
    const int form = (n < 0 || n == 1) ? 0 : 1;
    return it->value(qMin<qsizetype>(form, it->size() - 1));
}

QString Catalog::translate(const char *, const char *source, const char *, int n) const {
    // The C++ strings are extracted without their class name as context.
    return lookup({}, QString::fromUtf8(source), n);
}

QString I18nContext::i18n(const QString &text, const QVariant &a1, const QVariant &a2,
                          const QVariant &a3, const QVariant &a4) const {
    return i18nc({}, text, a1, a2, a3, a4);
}

QString I18nContext::i18nc(const QString &context, const QString &text, const QVariant &a1,
                           const QVariant &a2, const QVariant &a3, const QVariant &a4) const {
    const QString t = m_catalog->lookup(context, text);
    return substitute(t.isEmpty() ? text : t, {a1, a2, a3, a4});
}

QString I18nContext::i18np(const QString &singular, const QString &plural, const QVariant &n,
                           const QVariant &a2, const QVariant &a3) const {
    return i18ncp({}, singular, plural, n, a2, a3);
}

QString I18nContext::i18ncp(const QString &context, const QString &singular, const QString &plural,
                            const QVariant &n, const QVariant &a2, const QVariant &a3) const {
    const qint64 count = qAbs(n.toLongLong());
    const QString t = m_catalog->lookup(context, singular, count);
    return substitute(!t.isEmpty() ? t : (count == 1 ? singular : plural), {n, a2, a3});
}
