// Unit tests for the pure UI-model helpers in contents/ui/UsageUiModel.js.
//
// The UI model is deliberately framework-free JavaScript (no Qt imports), so
// it can be loaded into a QJSEngine and exercised here. Phase 0 of
// PLAN_REDISENO_UI_KDE.md requires tests for: global tightest, per-provider
// tightest, valid-selection fallback, freshness, empty lists, and invalid
// limits.
//
// Each fixture is a plain JS object shaped like the C++ Provider/UsageLimit
// gadgets. We build them inside the engine (rather than via the C++ types) so
// the test stays decoupled from the plugin's QML registration.

#include <QtTest/QtTest>
#include <QFile>
#include <QTextStream>
#include <QDateTime>
#include <QJSEngine>
#include <QJSValue>
#include <QCoreApplication>

class UiModelTest : public QObject {
    Q_OBJECT
private:
    QString readJs(const QString &relPath) const {
        QFile f(relPath);
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
            return QString();
        QTextStream s(&f);
        return s.readAll();
    }

    // Load UsageUiModel.js and return the engine + the module object.
    // Caller keeps the engine alive for the lifetime of the returned value.
    QJSValue loadModel(QJSEngine &engine) const {
        const QString src = readJs(QStringLiteral("contents/ui/UsageUiModel.js"));
        Q_ASSERT(!src.isEmpty());
        engine.evaluate(src);
        return engine.globalObject();
    }

    // Build a provider gadget in-engine. limits is a JS array literal string.
    QJSValue makeProvider(QJSEngine &engine,
                          const QString &name, int state, bool enabled,
                          bool available, const QString &limitsJs,
                          qint64 ageSeconds, bool hasTimestamp) const
    {
        QString tsExpr = hasTimestamp
            ? QStringLiteral("new Date(Date.now() - %1*1000)").arg(ageSeconds)
            : QStringLiteral("null");
        QString expr = QStringLiteral(
            "(function(){ var pct=function(u,t){ return t>0 ? (u/t)*100 : 0; };"
            " var mk=function(label,u,t,unit,reset){"
            "  var p=pct(u,t); return {label:label,used:u,total:t,unit:unit,"
            "  resetDescription:reset||'',percent:p,remainingPercent:100-p}; };"
            " var lims=%2.map(function(a){return mk.apply(null,a);});"
            " return {name:'%1', state:%3, enabled:%5, available:%6,"
            "  statusMessage:'', lastUpdated:%4, limits:lims}; })()")
            .arg(name, limitsJs, QString::number(state), tsExpr,
                 enabled ? QStringLiteral("true") : QStringLiteral("false"),
                 available ? QStringLiteral("true") : QStringLiteral("false"));
        QJSValue v = engine.evaluate(expr);
        return v;
    }

private slots:
    void testValidLimits_filtersZeroTotal();
    void testTightestLimit_picksLowestRemaining();
    void testGlobalTightest_acrossProviders();
    void testGlobalTightest_empty();
    void testGlobalTightest_skipsDisabled();
    void testFreshness_now();
    void testFreshness_partial();
    void testFreshness_stale();
    void testSafeSelectedProvider_keepsConfigured();
    void testSafeSelectedProvider_fallsBack();
    void testSafeSelectedProvider_empty();
    void testEffectiveLogoTheme_autoAndManual();
    void testProviderLogo_selectsAndFallsBack();
    void testSeverity_thresholds();
    void testAgeParts();
    void testRoundedPercent_clamps();
    void testCanvasColor_serializesQmlChannels();
    void testAsciiMeter_styles();
};

void UiModelTest::testValidLimits_filtersZeroTotal()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QJSValue provider = makeProvider(eng, "X", 1, true, true,
        "[['a',1,1,'',''], ['b',0,0,'',''], ['c',3,10,'','']]", 60, true);
    QJSValue result = g.property("validLimits").call({provider});
    QVERIFY2(!result.isError(), "validLimits threw");
    QCOMPARE(result.property("length").toInt(), 2); // 0-total dropped
}

void UiModelTest::testTightestLimit_picksLowestRemaining()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    // 80% left, 20% left → tightest is 20
    QJSValue provider = makeProvider(eng, "X", 1, true, true,
        "[['a',20,100,'',''], ['b',80,100,'','']]", 60, true);
    QJSValue best = g.property("tightestLimit").call({provider});
    QVERIFY2(!best.isError(), "tightestLimit threw");
    QCOMPARE(best.property("remainingPercent").toNumber(), 20.0);
}

void UiModelTest::testGlobalTightest_acrossProviders()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QJSValue a = makeProvider(eng, "A", 1, true, true,
        "[['x',50,100,'','']]", 60, true);     // 50 left
    QJSValue b = makeProvider(eng, "B", 1, true, true,
        "[['y',85,100,'','']]", 60, true);     // 15 left → winner
    QJSValue c = makeProvider(eng, "C", 1, true, true,
        "[['z',30,100,'','']]", 60, true);     // 70 left
    QJSValue list = eng.newArray(3);
    list.setProperty(0, a); list.setProperty(1, b); list.setProperty(2, c);
    QJSValue w = g.property("globalTightest").call({list});
    QVERIFY2(!w.isError(), "globalTightest threw");
    QCOMPARE(w.property("provider").property("name").toString(), QStringLiteral("B"));
    QCOMPARE(w.property("remainingPercent").toNumber(), 15.0);
}

void UiModelTest::testGlobalTightest_empty()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QJSValue emptyArr = eng.newArray(0);
    QJSValue w = g.property("globalTightest").call({emptyArr});
    QVERIFY2(!w.isError(), "globalTightest threw on empty");
    QVERIFY(w.isNull() || w.isUndefined());
}

void UiModelTest::testGlobalTightest_skipsDisabled()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    // Disabled provider has the tightest data but must be ignored.
    QJSValue off = makeProvider(eng, "Off", 1, false, true,
        "[['k',99,100,'','']]", 60, true);     // 1 left but disabled
    QJSValue on = makeProvider(eng, "On", 1, true, true,
        "[['k',40,100,'','']]", 60, true);     // 60 left, enabled
    QJSValue list = eng.newArray(2);
    list.setProperty(0, off); list.setProperty(1, on);
    QJSValue w = g.property("globalTightest").call({list});
    QCOMPARE(w.property("provider").property("name").toString(), QStringLiteral("On"));
}

void UiModelTest::testFreshness_now()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QJSValue p = makeProvider(eng, "A", 1, true, true,
        "[['x',50,100,'','']]", 30, true); // 30s ago
    QJSValue list = eng.newArray(1); list.setProperty(0, p);
    qint64 now = QDateTime::currentMSecsSinceEpoch();
    QJSValue f = g.property("freshness").call({list, (double)now});
    QVERIFY2(!f.isError(), "freshness threw");
    QCOMPARE(f.property("enabledCount").toInt(), 1);
    QCOMPARE(f.property("dataCount").toInt(), 1);
    QCOMPARE(f.property("anyError").toBool(), false);
    QCOMPARE(f.property("partial").toBool(), false);
    QCOMPARE(f.property("category").toString(), QStringLiteral("now"));
}

void UiModelTest::testFreshness_partial()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QJSValue ok = makeProvider(eng, "A", 1, true, true,
        "[['x',50,100,'','']]", 60, true);
    // Provider in Error state WITH cached data still counts as data + error.
    QJSValue err = makeProvider(eng, "B", 2, true, true,
        "[['y',80,100,'','']]", 60, true);
    QJSValue list = eng.newArray(2); list.setProperty(0, ok); list.setProperty(1, err);
    qint64 now = QDateTime::currentMSecsSinceEpoch();
    QJSValue f = g.property("freshness").call({list, (double)now});
    QCOMPARE(f.property("anyError").toBool(), true);
    QCOMPARE(f.property("partial").toBool(), true); // data present + an error
}

void UiModelTest::testFreshness_stale()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    // 8h ago → beyond STALE_MS (6h)
    QJSValue p = makeProvider(eng, "A", 1, true, true,
        "[['x',50,100,'','']]", 8 * 3600, true);
    QJSValue list = eng.newArray(1); list.setProperty(0, p);
    qint64 now = QDateTime::currentMSecsSinceEpoch();
    QJSValue f = g.property("freshness").call({list, (double)now});
    QCOMPARE(f.property("category").toString(), QStringLiteral("stale"));
}

void UiModelTest::testSafeSelectedProvider_keepsConfigured()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QJSValue a = makeProvider(eng, "A", 1, true, true, "[['x',50,100,'','']]", 60, true);
    QJSValue b = makeProvider(eng, "B", 1, true, true, "[['y',50,100,'','']]", 60, true);
    QJSValue list = eng.newArray(2); list.setProperty(0, a); list.setProperty(1, b);
    QJSValue sel = g.property("safeSelectedProvider").call(
        {list, QStringLiteral("B")});
    QCOMPARE(sel.toString(), QStringLiteral("B"));
}

void UiModelTest::testSafeSelectedProvider_fallsBack()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    // Configured "gone" → fall back to first enabled-with-data.
    QJSValue a = makeProvider(eng, "A", 1, true, true, "[['x',50,100,'','']]", 60, true);
    QJSValue list = eng.newArray(1); list.setProperty(0, a);
    QJSValue sel = g.property("safeSelectedProvider").call(
        {list, QStringLiteral("gone")});
    QCOMPARE(sel.toString(), QStringLiteral("A"));
}

void UiModelTest::testSafeSelectedProvider_empty()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QJSValue emptyArr = eng.newArray(0);
    QJSValue sel = g.property("safeSelectedProvider").call(
        {emptyArr, QStringLiteral("whatever")});
    QCOMPARE(sel.toString(), QStringLiteral(""));
}

void UiModelTest::testEffectiveLogoTheme_autoAndManual()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QJSValue light = eng.evaluate(QStringLiteral("({r:0.95,g:0.95,b:0.95})"));
    QJSValue dark = eng.evaluate(QStringLiteral("({r:0.08,g:0.08,b:0.08})"));

    QCOMPARE(g.property("effectiveLogoTheme").call(
        {QStringLiteral("auto"), light}).toString(), QStringLiteral("light"));
    QCOMPARE(g.property("effectiveLogoTheme").call(
        {QStringLiteral("auto"), dark}).toString(), QStringLiteral("dark"));
    // A manual choice must win even when the measured background disagrees.
    QCOMPARE(g.property("effectiveLogoTheme").call(
        {QStringLiteral("dark"), light}).toString(), QStringLiteral("dark"));
    QCOMPARE(g.property("effectiveLogoTheme").call(
        {QStringLiteral("light"), dark}).toString(), QStringLiteral("light"));
}

void UiModelTest::testProviderLogo_selectsAndFallsBack()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QJSValue provider = eng.evaluate(QStringLiteral(
        "({brandIconLightPath:'light.png',brandIconDarkPath:'dark.png',"
        "brandIconPath:'legacy.png'})"));
    QJSValue light = eng.evaluate(QStringLiteral("({r:1,g:1,b:1})"));
    QJSValue dark = eng.evaluate(QStringLiteral("({r:0,g:0,b:0})"));

    QCOMPARE(g.property("providerLogo").call(
        {provider, QStringLiteral("auto"), light}).toString(),
        QStringLiteral("light.png"));
    QCOMPARE(g.property("providerLogo").call(
        {provider, QStringLiteral("auto"), dark}).toString(),
        QStringLiteral("dark.png"));

    QJSValue noLight = eng.evaluate(QStringLiteral(
        "({brandIconLightPath:'',brandIconDarkPath:'dark.png',"
        "brandIconPath:'legacy.png'})"));
    QCOMPARE(g.property("providerLogo").call(
        {noLight, QStringLiteral("light"), dark}).toString(),
        QStringLiteral("dark.png"));
}

void UiModelTest::testSeverity_thresholds()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QCOMPARE(g.property("severity").call({50}).toString(), QStringLiteral("normal"));
    QCOMPARE(g.property("severity").call({40}).toString(), QStringLiteral("attention"));
    QCOMPARE(g.property("severity").call({15}).toString(), QStringLiteral("attention"));
    QCOMPARE(g.property("severity").call({14}).toString(), QStringLiteral("critical"));
    QCOMPARE(g.property("severity").call({0}).toString(), QStringLiteral("critical"));
}

void UiModelTest::testAgeParts()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QJSValue nowJs = g.property("ageParts").call({(double)5000});
    QCOMPARE(nowJs.property("unit").toString(), QStringLiteral("now"));
    QJSValue minJs = g.property("ageParts").call({(double)(5 * 60 * 1000)});
    QCOMPARE(minJs.property("unit").toString(), QStringLiteral("minutes"));
    QCOMPARE(minJs.property("value").toInt(), 5);
    QJSValue hrJs = g.property("ageParts").call({(double)(3 * 3600 * 1000)});
    QCOMPARE(hrJs.property("unit").toString(), QStringLiteral("hours"));
    QCOMPARE(hrJs.property("value").toInt(), 3);
    QJSValue dayJs = g.property("ageParts").call({(double)(2 * 86400 * 1000)});
    QCOMPARE(dayJs.property("unit").toString(), QStringLiteral("days"));
    QCOMPARE(dayJs.property("value").toInt(), 2);
}

void UiModelTest::testRoundedPercent_clamps()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QCOMPARE(g.property("roundedPercent").call({53.4}).toInt(), 53);
    QCOMPARE(g.property("roundedPercent").call({-5}).toInt(), 0);
    QCOMPARE(g.property("roundedPercent").call({150}).toInt(), 100);
    // non-numeric → null (caller renders placeholder)
    QJSValue nan = g.property("roundedPercent").call({QJSValue()});
    QVERIFY(nan.isNull());
}

void UiModelTest::testCanvasColor_serializesQmlChannels()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);

    QJSValue opaque = eng.evaluate(QStringLiteral("({r:1,g:0.5,b:0,a:1})"));
    QCOMPARE(g.property("canvasColor").call({opaque}).toString(),
             QStringLiteral("rgba(255,128,0,1)"));

    // The translucent theme divider must retain its alpha instead of being
    // interpreted as an invalid style and reverting to Canvas' black default.
    QJSValue translucent = eng.evaluate(
        QStringLiteral("({r:0.1,g:0.2,b:0.3,a:0.15})"));
    QCOMPARE(g.property("canvasColor").call({translucent}).toString(),
             QStringLiteral("rgba(26,51,77,0.15)"));
}

void UiModelTest::testAsciiMeter_styles()
{
    QJSEngine eng;
    QJSValue g = loadModel(eng);
    QJSValue fn = g.property("asciiMeter");
    QVERIFY(fn.isCallable());

    // hash / dots / braille honour their glyphs instead of always drawing blocks.
    QCOMPARE(fn.call({QStringLiteral("hash"), 4, 50.0}).toString(),
             QStringLiteral("[##--]"));
    QCOMPARE(fn.call({QStringLiteral("dots"), 4, 75.0}).toString(),
             QString::fromUtf8("[●●●○]"));
    QCOMPARE(fn.call({QStringLiteral("braille"), 2, 100.0}).toString(),
             QString::fromUtf8("[⣿⣿]"));

    // blocks + the legacy "ascii" alias both draw the original glyph set.
    QCOMPARE(fn.call({QStringLiteral("blocks"), 4, 50.0}).toString(),
             QString::fromUtf8("[██░░]"));
    QCOMPARE(fn.call({QStringLiteral("ascii"), 4, 50.0}).toString(),
             QString::fromUtf8("[██░░]"));

    // No-data placeholder (pct < 0), regardless of style.
    QCOMPARE(fn.call({QStringLiteral("hash"), 4, -1.0}).toString(),
             QString::fromUtf8("[—]"));
}

// Custom main (instead of QTEST_GUILESS_MAIN): redirect XDG_* before
// QCoreApplication exists so this test never touches the developer's real
// ~/.config/aiusage or cache, even though the UI-model helpers are pure
// (ARQ-12 / S-05, defence in depth).
int main(int argc, char **argv) {
    qputenv("XDG_CONFIG_HOME", "/tmp/aiusage-test-config");
    qputenv("XDG_DATA_HOME", "/tmp/aiusage-test-data");
    QCoreApplication app(argc, argv);
    UiModelTest tc;
    return QTest::qExec(&tc, argc, argv);
}
#include "test_uimodel.moc"
