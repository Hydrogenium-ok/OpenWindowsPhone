#include "SystemLauncher.h"
#include "core.h"

#include <QColor>
#include <QCoreApplication>
#include <QDateTime>
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusError>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QFont>
#include <QGuiApplication>
#include <QHash>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonParseError>
#include <QJsonValue>
#include <QLinearGradient>
#include <QLocale>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPainter>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QScreen>
#include <QSet>
#include <QSslSocket>
#include <QStandardPaths>
#include <QThread>
#include <QTimer>
#include <QUrl>
#include <QUrlQuery>
#include <QSocketNotifier>
#include <QVariantMap>
#include <QWindow>
#include <QSysInfo>

#include <algorithm>
#include <cmath>
#include <memory>

namespace {

constexpr auto kFdroidIndexUrl = "https://f-droid.org/repo/index-v1.json";
constexpr auto kFdroidRepo = "https://f-droid.org/repo/";
constexpr auto kFdroidCacheMaxAge = 7LL * 24 * 60 * 60;
constexpr auto kUserAgent = "OWP-Store/1.0 (+https://github.com/owp)";
constexpr auto kWeatherUserAgent = "OWPMetroShell/1.0";
constexpr auto kMapUserAgent = "OWP-Metro-Shell/1.1";
constexpr auto kNominatimUrl = "https://nominatim.openstreetmap.org/search";
constexpr auto kGeocodeUrl = "https://geocoding-api.open-meteo.com/v1/search";
constexpr auto kForecastUrl = "https://api.open-meteo.com/v1/forecast";
constexpr auto kGeoClueService = "org.freedesktop.GeoClue2";
constexpr auto kGeoClueManagerPath = "/org/freedesktop/GeoClue2/Manager";
constexpr auto kGeoClueManagerInterface = "org.freedesktop.GeoClue2.Manager";
constexpr auto kGeoClueClientInterface = "org.freedesktop.GeoClue2.Client";
constexpr auto kGeoClueLocationInterface = "org.freedesktop.GeoClue2.Location";
constexpr auto kStoreTmp = "/tmp/owp-store";
constexpr auto kDemoMusicDir = "/tmp/owp-music";
constexpr auto kDemoPicturesDir = "/tmp/owp-pictures";

QString ownedString(char *text)
{
    QString result = text ? QString::fromUtf8(text) : QString();
    owp_free(text);
    return result;
}

QString expandUserPath(const QString &path)
{
    QByteArray local = path.toUtf8();
    char *expanded = owp_expand_path(local.constData());
    return ownedString(expanded);
}

const QStringList &audioExtensions()
{
    static const QStringList values = {
        QStringLiteral("mp3"), QStringLiteral("flac"), QStringLiteral("ogg"),
        QStringLiteral("wav"), QStringLiteral("m4a"), QStringLiteral("opus")
    };
    return values;
}

const QStringList &pictureExtensions()
{
    static const QStringList values = {
        QStringLiteral("png"), QStringLiteral("jpg"),
        QStringLiteral("jpeg"), QStringLiteral("webp")
    };
    return values;
}

const QStringList &textExtensions()
{
    static const QStringList values = {
        QStringLiteral("txt"), QStringLiteral("md"), QStringLiteral("json"),
        QStringLiteral("py"), QStringLiteral("qml"), QStringLiteral("sh"),
        QStringLiteral("log"), QStringLiteral("conf")
    };
    return values;
}

bool hasExtension(const QString &path, const QStringList &extensions)
{
    return extensions.contains(QFileInfo(path).suffix().toLower());
}

QString fileExtension(const QString &name)
{
    const int dot = name.lastIndexOf(QLatin1Char('.'));
    if (dot <= 0)
        return QString();
    return name.mid(dot + 1).toLower();
}

QString cleanCommand(const QString &command)
{
    QString cleaned = command;
    static const QRegularExpression fieldCodes(QStringLiteral("%(?:[uUfFick])"));
    cleaned.remove(fieldCodes);
    static const QRegularExpression whitespace(QStringLiteral("\\s+"));
    cleaned.replace(whitespace, QStringLiteral(" "));
    return cleaned.trimmed();
}

bool hasShellMeta(const QString &command)
{
    static const QRegularExpression meta(QStringLiteral("[|&;<>()$`\\n]"));
    return command.contains(meta);
}

QJsonArray starterApps()
{
    static const QJsonArray apps = {
        QJsonObject{
            {QStringLiteral("appId"), QStringLiteral("newpipe")},
            {QStringLiteral("packageName"), QStringLiteral("org.schabi.newpipe")},
            {QStringLiteral("name"), QStringLiteral("NewPipe")},
            {QStringLiteral("developer"), QStringLiteral("Team NewPipe")},
            {QStringLiteral("category"), QStringLiteral("multimedia")},
            {QStringLiteral("summary"), QStringLiteral("Lightweight YouTube frontend without Google services.")},
            {QStringLiteral("description"), QStringLiteral("A lightweight YouTube frontend for Android. Play videos and music, download audio or video, and follow channels without Google services. Subscriptions, playlists and background playback work without a Google account or proprietary libraries.")},
            {QStringLiteral("featured"), true},
        },
        QJsonObject{
            {QStringLiteral("appId"), QStringLiteral("vlc")},
            {QStringLiteral("packageName"), QStringLiteral("org.videolan.vlc")},
            {QStringLiteral("name"), QStringLiteral("VLC for Android")},
            {QStringLiteral("developer"), QStringLiteral("VideoLAN")},
            {QStringLiteral("category"), QStringLiteral("multimedia")},
            {QStringLiteral("summary"), QStringLiteral("Plays almost any audio and video format.")},
            {QStringLiteral("description"), QStringLiteral("A free and open source cross-platform multimedia player that plays most video and audio formats without extra codecs. It supports playlists, subtitles, network streams and audio-only playback.")},
            {QStringLiteral("featured"), true},
        },
        QJsonObject{
            {QStringLiteral("appId"), QStringLiteral("kore")},
            {QStringLiteral("packageName"), QStringLiteral("org.xbmc.kore")},
            {QStringLiteral("name"), QStringLiteral("Kore")},
            {QStringLiteral("developer"), QStringLiteral("XBMC Foundation")},
            {QStringLiteral("category"), QStringLiteral("multimedia")},
            {QStringLiteral("summary"), QStringLiteral("Official Kodi remote control.")},
            {QStringLiteral("description"), QStringLiteral("The official remote control for Kodi. Browse your media library, control playback and manage your Kodi media center. It can also start and stop the Kodi application on the local network.")},
            {QStringLiteral("featured"), false},
        },
        QJsonObject{
            {QStringLiteral("appId"), QStringLiteral("termux")},
            {QStringLiteral("packageName"), QStringLiteral("com.termux")},
            {QStringLiteral("name"), QStringLiteral("Termux")},
            {QStringLiteral("developer"), QStringLiteral("Termux")},
            {QStringLiteral("category"), QStringLiteral("development")},
            {QStringLiteral("summary"), QStringLiteral("Terminal emulator and Linux environment.")},
            {QStringLiteral("description"), QStringLiteral("A terminal emulator and Linux environment for Android, with a full package manager and support for common command line tools. It can run scripts, edit files and install many command line packages.")},
            {QStringLiteral("featured"), true},
        },
        QJsonObject{
            {QStringLiteral("appId"), QStringLiteral("organicmaps")},
            {QStringLiteral("packageName"), QStringLiteral("app.organicmaps")},
            {QStringLiteral("name"), QStringLiteral("Organic Maps")},
            {QStringLiteral("developer"), QStringLiteral("Organic Maps")},
            {QStringLiteral("category"), QStringLiteral("navigation")},
            {QStringLiteral("summary"), QStringLiteral("Offline maps and navigation without tracking.")},
            {QStringLiteral("description"), QStringLiteral("Offline maps and navigation for hiking, biking and driving. Privacy-focused, with no tracking and no ads. Maps can be downloaded for entire regions and used without a connection.")},
            {QStringLiteral("featured"), true},
        },
        QJsonObject{
            {QStringLiteral("appId"), QStringLiteral("fdroid")},
            {QStringLiteral("packageName"), QStringLiteral("org.fdroid.fdroid")},
            {QStringLiteral("name"), QStringLiteral("F-Droid")},
            {QStringLiteral("developer"), QStringLiteral("F-Droid Limited")},
            {QStringLiteral("category"), QStringLiteral("system")},
            {QStringLiteral("summary"), QStringLiteral("Catalogue of free and open source Android apps.")},
            {QStringLiteral("description"), QStringLiteral("An installable catalogue of free and open source Android applications. Browse, install and keep apps up to date. F-Droid only distributes apps built from publicly available source code.")},
            {QStringLiteral("featured"), false},
        },
        QJsonObject{
            {QStringLiteral("appId"), QStringLiteral("antennapod")},
            {QStringLiteral("packageName"), QStringLiteral("de.danoeh.antennapod")},
            {QStringLiteral("name"), QStringLiteral("AntennaPod")},
            {QStringLiteral("developer"), QStringLiteral("AntennaPod")},
            {QStringLiteral("category"), QStringLiteral("multimedia")},
            {QStringLiteral("summary"), QStringLiteral("Open source podcast manager.")},
            {QStringLiteral("description"), QStringLiteral("A podcast manager for Android. Subscribe to feeds, stream or download episodes and control playback with a sleep timer. It also supports playback speed control and automatic episode cleanup.")},
            {QStringLiteral("featured"), false},
        },
        QJsonObject{
            {QStringLiteral("appId"), QStringLiteral("keepassdx")},
            {QStringLiteral("packageName"), QStringLiteral("com.kunzisoft.keepass.libre")},
            {QStringLiteral("name"), QStringLiteral("KeePassDX")},
            {QStringLiteral("developer"), QStringLiteral("Kunzisoft")},
            {QStringLiteral("category"), QStringLiteral("security")},
            {QStringLiteral("summary"), QStringLiteral("Secure KeePass-compatible password manager.")},
            {QStringLiteral("description"), QStringLiteral("A secure and open source password manager compatible with KeePass databases. Fill credentials with the built-in keyboard. Databases stay encrypted and can be unlocked with a key file or biometrics.")},
            {QStringLiteral("featured"), false},
        },
        QJsonObject{
            {QStringLiteral("appId"), QStringLiteral("fossify-gallery")},
            {QStringLiteral("packageName"), QStringLiteral("org.fossify.gallery")},
            {QStringLiteral("name"), QStringLiteral("Fossify Gallery")},
            {QStringLiteral("developer"), QStringLiteral("Fossify")},
            {QStringLiteral("category"), QStringLiteral("multimedia")},
            {QStringLiteral("summary"), QStringLiteral("Fast and private photo and video gallery.")},
            {QStringLiteral("description"), QStringLiteral("A simple, fast and privacy-friendly photo and video gallery with editing, slideshow and widget support. It also offers folder sorting, favourites and basic image adjustments.")},
            {QStringLiteral("featured"), false},
        },
        QJsonObject{
            {QStringLiteral("appId"), QStringLiteral("fossify-messages")},
            {QStringLiteral("packageName"), QStringLiteral("org.fossify.messages")},
            {QStringLiteral("name"), QStringLiteral("Fossify Messages")},
            {QStringLiteral("developer"), QStringLiteral("Fossify")},
            {QStringLiteral("category"), QStringLiteral("communication")},
            {QStringLiteral("summary"), QStringLiteral("Lightweight open source SMS and MMS messenger.")},
            {QStringLiteral("description"), QStringLiteral("A lightweight open source SMS and MMS messenger with a clean interface, blocking and backup support. Messages can be searched, archived and exported without cloud services.")},
            {QStringLiteral("featured"), false},
        },
    };
    return apps;
}

bool isSystemPackage(const QString &package)
{
    const QString lowered = package.toLower();
    if (lowered == QStringLiteral("android"))
        return true;
    static const QStringList prefixes = {
        QStringLiteral("com.android."), QStringLiteral("org.lineageos."),
        QStringLiteral("org.waydroid."), QStringLiteral("android.")
    };
    for (const QString &prefix : prefixes) {
        if (lowered.startsWith(prefix))
            return true;
    }
    return false;
}

QString sanitizePackage(const QString &package)
{
    QString result = package;
    static const QRegularExpression invalid(QStringLiteral("[^A-Za-z0-9_.-]"));
    result.replace(invalid, QStringLiteral("_"));
    return result;
}

QString imapQuoted(const QString &value)
{
    QString escaped = value;
    escaped.replace(QLatin1Char('\\'), QStringLiteral("\\\\"));
    escaped.replace(QLatin1Char('"'), QStringLiteral("\\\""));
    return QLatin1Char('"') + escaped + QLatin1Char('"');
}

/* Minimal asynchronous IMAP validator.  It connects with QSslSocket, logs in,
 * selects INBOX and reports success; this is the same "credentials are valid"
 * contract that MailApp.qml consumes. */
class ImapCheck : public QObject
{
public:
    using Done = std::function<void(bool, const QString &)>;

    ImapCheck(const QString &host, int port, const QString &user,
              const QString &password, Done done, QObject *parent = nullptr)
        : QObject(parent), m_host(host), m_port(port), m_user(user),
          m_password(password), m_done(std::move(done))
    {
        m_socket = new QSslSocket(this);
        m_timeout = new QTimer(this);
        m_timeout->setSingleShot(true);
        m_timeout->setInterval(20000);
        connect(m_timeout, &QTimer::timeout, this, [this]() {
            fail(QStringLiteral("timeout"));
        });
        connect(m_socket, &QSslSocket::encrypted, this, [this]() {
            m_state = 1;
            send(QStringLiteral("a1 LOGIN ") + imapQuoted(m_user) + QLatin1Char(' ')
                 + imapQuoted(m_password) + QStringLiteral("\r\n"));
        });
        connect(m_socket, &QSslSocket::readyRead, this, [this]() {
            process();
        });
        connect(m_socket, &QSslSocket::errorOccurred, this,
                [this](QAbstractSocket::SocketError) {
            if (!m_finished)
                fail(m_socket->errorString());
        });
        connect(m_socket, &QSslSocket::disconnected, this, [this]() {
            if (!m_finished)
                fail(QStringLiteral("connection closed"));
        });
    }

    void start()
    {
        m_timeout->start();
        m_socket->connectToHostEncrypted(m_host, static_cast<quint16>(m_port));
    }

private:
    void send(const QString &line)
    {
        m_socket->write(line.toUtf8());
        m_socket->flush();
    }

    void process()
    {
        m_buffer += m_socket->readAll();
        forever {
            const int newline = m_buffer.indexOf("\r\n");
            if (newline < 0)
                break;
            const QByteArray raw = m_buffer.left(newline);
            m_buffer.remove(0, newline + 2);
            const QString line = QString::fromUtf8(raw).trimmed();
            if (line.isEmpty())
                continue;
            if (m_state == 1
                    && (line.startsWith(QStringLiteral("a1 OK"))
                        || line.startsWith(QStringLiteral("a1 PREAUTH")))) {
                m_state = 2;
                send(QStringLiteral("a2 SELECT INBOX\r\n"));
            } else if (m_state >= 1
                       && (line.startsWith(QStringLiteral("a1 NO"))
                           || line.startsWith(QStringLiteral("a1 BAD")))) {
                fail(line);
                return;
            } else if (m_state == 2
                       && line.startsWith(QStringLiteral("a2 OK"))) {
                succeed();
                return;
            } else if (m_state == 2
                       && (line.startsWith(QStringLiteral("a2 NO"))
                           || line.startsWith(QStringLiteral("a2 BAD")))) {
                fail(line);
                return;
            } else if (line.startsWith(QStringLiteral("* BYE"))) {
                fail(line);
                return;
            }
        }
    }

    void succeed()
    {
        if (m_finished)
            return;
        m_finished = true;
        m_timeout->stop();
        m_socket->disconnectFromHost();
        Done done = m_done;
        m_done = nullptr;
        if (done)
            done(true, QStringLiteral("[]"));
        deleteLater();
    }

    void fail(const QString &message)
    {
        if (m_finished)
            return;
        m_finished = true;
        m_timeout->stop();
        m_socket->abort();
        Done done = m_done;
        m_done = nullptr;
        if (done)
            done(false, message.left(500));
        deleteLater();
    }

    QSslSocket *m_socket = nullptr;
    QTimer *m_timeout = nullptr;
    QString m_host;
    int m_port = 993;
    QString m_user;
    QString m_password;
    QByteArray m_buffer;
    int m_state = 0;
    bool m_finished = false;
    Done m_done;
};

void appendLe16(QByteArray &data, quint16 value)
{
    data.append(static_cast<char>(value & 0xff));
    data.append(static_cast<char>((value >> 8) & 0xff));
}

void appendLe32(QByteArray &data, quint32 value)
{
    data.append(static_cast<char>(value & 0xff));
    data.append(static_cast<char>((value >> 8) & 0xff));
    data.append(static_cast<char>((value >> 16) & 0xff));
    data.append(static_cast<char>((value >> 24) & 0xff));
}

bool writeDemoWav(const QString &path, const QList<double> &notes)
{
    const int sampleRate = 22050;
    const double noteLength = 0.32;
    const double amplitude = 0.3;
    const int count = static_cast<int>(sampleRate * noteLength);

    QByteArray samples;
    samples.reserve(notes.size() * count * 2);
    for (double frequency : notes) {
        for (int index = 0; index < count; ++index) {
            const double moment = static_cast<double>(index) / sampleRate;
            const double attack = std::min(1.0, moment * 20.0);
            const double release = std::min(1.0, (noteLength - moment) * 10.0);
            const double envelope = std::max(0.0, attack * release);
            double wave = std::sin(2.0 * M_PI * frequency * moment);
            wave += 0.3 * std::sin(2.0 * M_PI * frequency * 2.0 * moment);
            double value = wave * amplitude * envelope;
            value = std::max(-1.0, std::min(1.0, value));
            const qint16 sample = static_cast<qint16>(value * 32767.0);
            samples.append(static_cast<char>(sample & 0xff));
            samples.append(static_cast<char>((sample >> 8) & 0xff));
        }
    }

    QByteArray wav;
    wav.append("RIFF", 4);
    appendLe32(wav, static_cast<quint32>(36 + samples.size()));
    wav.append("WAVEfmt ", 8);
    appendLe32(wav, 16);
    appendLe16(wav, 1);
    appendLe16(wav, 1);
    appendLe32(wav, static_cast<quint32>(sampleRate));
    appendLe32(wav, static_cast<quint32>(sampleRate * 2));
    appendLe16(wav, 2);
    appendLe16(wav, 16);
    wav.append("data", 4);
    appendLe32(wav, static_cast<quint32>(samples.size()));
    wav.append(samples);

    QDir().mkpath(QFileInfo(path).absolutePath());
    QFile file(path);
    if (!file.open(QIODevice::WriteOnly))
        return false;
    return file.write(wav) == wav.size();
}

void drawDemoPicture(const QString &path, const QString &title,
                     const QString &top, const QString &bottom,
                     const QString &accent, const QString &shape)
{
    const int width = 960;
    const int height = 600;
    QImage image(width, height, QImage::Format_RGB32);
    image.fill(QColor(bottom));

    QPainter painter(&image);
    painter.setRenderHint(QPainter::Antialiasing, true);
    QLinearGradient gradient(0, 0, width, height);
    gradient.setColorAt(0.0, QColor(top));
    gradient.setColorAt(0.55, QColor(bottom));
    gradient.setColorAt(1.0, QColor(shape));
    painter.fillRect(image.rect(), gradient);

    painter.setPen(Qt::NoPen);
    painter.setBrush(QColor(shape));
    painter.drawEllipse(-140, 340, 560, 560);
    painter.setBrush(QColor(accent));
    painter.drawEllipse(620, -180, 520, 520);
    painter.setBrush(QColor(255, 255, 255, 28));
    painter.drawEllipse(180, 60, 460, 460);

    painter.setBrush(QColor(255, 255, 255, 235));
    painter.drawRect(64, 470, 270, 6);
    painter.setBrush(QColor(255, 255, 255, 120));
    painter.drawRect(64, 492, 150, 4);

    QFont titleFont(QStringLiteral("Sans Serif"), 52);
    titleFont.setBold(true);
    painter.setFont(titleFont);
    painter.setPen(QColor(255, 255, 255, 240));
    painter.drawText(QRect(64, 80, width - 128, 90),
                     Qt::AlignLeft | Qt::AlignVCenter, title);

    QFont smallFont(QStringLiteral("Sans Serif"), 15);
    painter.setFont(smallFont);
    painter.setPen(QColor(255, 255, 255, 170));
    painter.drawText(QRect(64, 170, width - 128, 40),
                     Qt::AlignLeft | Qt::AlignVCenter,
                     QStringLiteral("OWP  ·  METRO COLLECTION"));
    painter.end();

    QDir().mkpath(QFileInfo(path).absolutePath());
    image.save(path, "JPG", 92);
}

/* Real radio changes are only safe inside the dedicated OWP image. On a
 * desktop host the shell is just a demo, so nmcli / bluetoothctl must never
 * touch the developer's network adapters unless explicitly opted in. */
bool systemRadioCommandsAllowed()
{
    if (qEnvironmentVariable("OWP_SYSTEM_MODE") == QStringLiteral("1"))
        return true;
    return QFileInfo::exists(QStringLiteral("/etc/owp-live-iso"));
}

/* Read-only helpers also work on a desktop host: they only inspect the
 * command output and never change a radio. */
QString runCommand(const QString &program, const QStringList &arguments,
                   int timeoutMs = 2500)
{
    if (QStandardPaths::findExecutable(program).isEmpty())
        return QString();
    QProcess process;
    process.start(program, arguments);
    if (!process.waitForStarted(800))
        return QString();
    if (!process.waitForFinished(timeoutMs)) {
        process.kill();
        process.waitForFinished(500);
    }
    return QString::fromLocal8Bit(process.readAllStandardOutput()
                                  + process.readAllStandardError()).trimmed();
}

QStringList splitNmcliFields(const QString &line)
{
    QStringList fields;
    QString current;
    for (int i = 0; i < line.size(); ++i) {
        const QChar ch = line.at(i);
        if (ch == QLatin1Char('\\') && i + 1 < line.size()) {
            current.append(line.at(++i));
        } else if (ch == QLatin1Char(':')) {
            fields.append(current);
            current.clear();
        } else {
            current.append(ch);
        }
    }
    fields.append(current);
    return fields;
}

int signalToStrength(int signal)
{
    if (signal <= 0)
        return 0;
    return std::min(4, std::max(1, (signal + 24) / 25));
}

QVariantList demoWifiNetworks()
{
    QVariantList networks;
    const QList<QPair<QString, int>> demo = {
        {QStringLiteral("OWP_Lab"), 72},
        {QStringLiteral("Phone_Hotspot"), 54},
        {QStringLiteral("Cafe Guest"), 31}
    };
    for (const auto &entry : demo) {
        QVariantMap network;
        network.insert(QStringLiteral("ssid"), entry.first);
        network.insert(QStringLiteral("signal"), entry.second);
        network.insert(QStringLiteral("strength"), signalToStrength(entry.second));
        network.insert(QStringLiteral("secured"), entry.first != QStringLiteral("Cafe Guest"));
        network.insert(QStringLiteral("active"), false);
        networks.append(network);
    }
    return networks;
}

QVariantList demoBluetoothDevices()
{
    QVariantList devices;
    const QList<QPair<QString, QString>> demo = {
        {QStringLiteral("OWP Headphones"), QStringLiteral("00:11:22:33:44:55")},
        {QStringLiteral("Surface Mouse"), QStringLiteral("00:11:22:33:44:66")},
        {QStringLiteral("Lumia 950"), QStringLiteral("00:11:22:33:44:77")}
    };
    for (const auto &entry : demo) {
        QVariantMap device;
        device.insert(QStringLiteral("name"), entry.first);
        device.insert(QStringLiteral("address"), entry.second);
        device.insert(QStringLiteral("mac"), entry.second);
        device.insert(QStringLiteral("paired"), entry.first != QStringLiteral("Lumia 950"));
        device.insert(QStringLiteral("connected"), false);
        devices.append(device);
    }
    return devices;
}

} // namespace

/* Real device location through the freedesktop GeoClue2 D-Bus service.
 *
 * Used on tablets and phones (Debian, Ubuntu Touch, Droidian / Halium) where
 * GeoClue2 is the system location provider.  The lookup is asynchronous and
 * always terminates through the Done callback; any failure (service missing,
 * no permission/agent, no fix before the timeout) is reported so the caller
 * can fall back to IP geolocation. */
class GeoClueClient : public QObject
{
    Q_OBJECT

public:
    // ok, latitude, longitude, diagnostic message (empty on success)
    using Done = std::function<void(bool, double, double, const QString &)>;

    explicit GeoClueClient(Done done, QObject *parent = nullptr)
        : QObject(parent), m_done(std::move(done))
    {
        m_timeout = new QTimer(this);
        m_timeout->setSingleShot(true);
        // A cold GNSS fix can take a while; stay below the UI timeout so the
        // IP fallback still has time to answer.
        m_timeout->setInterval(20000);
        connect(m_timeout, &QTimer::timeout, this, [this]() {
            fail(QStringLiteral("location-timeout"));
        });
    }

    void start()
    {
        QDBusConnection bus = QDBusConnection::systemBus();
        if (!bus.isConnected()) {
            fail(QStringLiteral("system-bus-unavailable"));
            return;
        }
        QDBusConnectionInterface *iface = bus.interface();
        if (!iface
                || !iface->isServiceRegistered(
                       QStringLiteral("org.freedesktop.GeoClue2"))) {
            fail(QStringLiteral("geoclue-not-installed"));
            return;
        }

        m_timeout->start();
        QDBusMessage message = QDBusMessage::createMethodCall(
            QString::fromLatin1(kGeoClueService),
            QString::fromLatin1(kGeoClueManagerPath),
            QString::fromLatin1(kGeoClueManagerInterface),
            QStringLiteral("Start"));
        auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(message, 8000),
                                                    this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this,
                [this](QDBusPendingCallWatcher *call) {
            call->deleteLater();
            const QDBusPendingReply<QDBusObjectPath> reply = *call;
            if (reply.isError()) {
                fail(reply.error().message());
                return;
            }
            m_clientPath = reply.value().path();
            if (m_clientPath.isEmpty()) {
                fail(QStringLiteral("geoclue-empty-client"));
                return;
            }
            startClient();
        });
    }

private slots:
    void onLocationUpdated(const QDBusObjectPath &oldPath,
                           const QDBusObjectPath &newPath)
    {
        Q_UNUSED(oldPath)
        const QString path = newPath.path();
        if (path.isEmpty() || m_finished)
            return;
        m_locationPath = path;

        QDBusMessage message = QDBusMessage::createMethodCall(
            QString::fromLatin1(kGeoClueService), path,
            QStringLiteral("org.freedesktop.DBus.Properties"),
            QStringLiteral("GetAll"));
        message << QString::fromLatin1(kGeoClueLocationInterface);
        auto *watcher = new QDBusPendingCallWatcher(
            QDBusConnection::systemBus().asyncCall(message, 5000), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this,
                [this](QDBusPendingCallWatcher *call) {
            call->deleteLater();
            const QDBusPendingReply<QVariantMap> reply = *call;
            if (reply.isError()) {
                fail(reply.error().message());
                return;
            }
            const QVariantMap properties = reply.value();
            const double latitude =
                    properties.value(QStringLiteral("Latitude")).toDouble();
            const double longitude =
                    properties.value(QStringLiteral("Longitude")).toDouble();
            if (latitude == 0.0 && longitude == 0.0) {
                fail(QStringLiteral("geoclue-no-fix"));
                return;
            }
            succeed(latitude, longitude);
        });
    }

private:
    void startClient()
    {
        QDBusConnection bus = QDBusConnection::systemBus();

        // Ask for an exact fix but keep a zero distance threshold so the first
        // update is delivered immediately instead of after significant motion.
        QDBusMessage accuracy = QDBusMessage::createMethodCall(
            QString::fromLatin1(kGeoClueService), m_clientPath,
            QStringLiteral("org.freedesktop.DBus.Properties"),
            QStringLiteral("Set"));
        accuracy << QString::fromLatin1(kGeoClueClientInterface)
                 << QStringLiteral("DesiredAccuracy")
                 << QVariant::fromValue(QDBusVariant(
                        QVariant::fromValue<quint32>(8)));
        bus.asyncCall(accuracy, 3000);

        // LocationUpdated carries the object path of the current Location.
        m_signalConnected = bus.connect(
            QString::fromLatin1(kGeoClueService), m_clientPath,
            QString::fromLatin1(kGeoClueClientInterface),
            QStringLiteral("LocationUpdated"), this,
            SLOT(onLocationUpdated(QDBusObjectPath, QDBusObjectPath)));

        QDBusMessage start = QDBusMessage::createMethodCall(
            QString::fromLatin1(kGeoClueService), m_clientPath,
            QString::fromLatin1(kGeoClueClientInterface),
            QStringLiteral("Start"));
        auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(start, 8000),
                                                    this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this,
                [this](QDBusPendingCallWatcher *call) {
            call->deleteLater();
            const QDBusPendingReply<> reply = *call;
            if (reply.isError())
                fail(reply.error().message());
        });
    }

    void succeed(double latitude, double longitude)
    {
        finish(true, latitude, longitude, QString());
    }

    void fail(const QString &message)
    {
        finish(false, 0.0, 0.0, message);
    }

    void finish(bool ok, double latitude, double longitude,
                const QString &message)
    {
        if (m_finished)
            return;
        m_finished = true;
        if (m_timeout)
            m_timeout->stop();

        QDBusConnection bus = QDBusConnection::systemBus();
        if (!m_clientPath.isEmpty()) {
            if (m_signalConnected) {
                bus.disconnect(QString::fromLatin1(kGeoClueService),
                               m_clientPath,
                               QString::fromLatin1(kGeoClueClientInterface),
                               QStringLiteral("LocationUpdated"), this,
                               SLOT(onLocationUpdated(QDBusObjectPath,
                                                      QDBusObjectPath)));
                m_signalConnected = false;
            }
            QDBusMessage stop = QDBusMessage::createMethodCall(
                QString::fromLatin1(kGeoClueService), m_clientPath,
                QString::fromLatin1(kGeoClueClientInterface),
                QStringLiteral("Stop"));
            bus.asyncCall(stop, 2000);
        }

        Done done = m_done;
        m_done = nullptr;
        if (done)
            done(ok, latitude, longitude, message);
        deleteLater();
    }

    Done m_done;
    QTimer *m_timeout = nullptr;
    QString m_clientPath;
    QString m_locationPath;
    bool m_signalConnected = false;
    bool m_finished = false;
};

/* Freedesktop notification daemon façade.  External tools (notify-send,
 * Waydroid, mail clients) talk to org.freedesktop.Notifications and land in
 * exactly the same in-process notification bus as the shell's own apps. */
class NotificationAdaptor : public QDBusAbstractAdaptor
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Notifications")

public:
    explicit NotificationAdaptor(SystemLauncher *launcher)
        : QDBusAbstractAdaptor(launcher), m_launcher(launcher)
    {
    }

public slots:
    uint Notify(const QString &appName, uint replacesId,
                const QString &appIcon, const QString &summary,
                const QString &body, const QStringList &actions,
                const QVariantMap &hints, int expireTimeout)
    {
        Q_UNUSED(appIcon)
        Q_UNUSED(actions)
        Q_UNUSED(expireTimeout)

        QString appId = hints.value(QStringLiteral("desktop-entry")).toString();
        if (appId.isEmpty())
            appId = hints.value(QStringLiteral("app-id")).toString();
        if (appId.isEmpty()) {
            appId = appName.toLower().simplified();
            appId.replace(QLatin1Char(' '), QLatin1Char('-'));
        }
        const QString name = appName.trimmed().isEmpty()
                ? QStringLiteral("Application") : appName.trimmed();
        const QString title = summary.trimmed().isEmpty()
                ? name : summary.trimmed();
        return m_launcher->pushNotificationWithId(appId, name, title, body,
                                                  replacesId);
    }

    void CloseNotification(uint id)
    {
        Q_UNUSED(id)
    }

    QStringList GetCapabilities()
    {
        return {QStringLiteral("body"),
                QStringLiteral("body-markup"),
                QStringLiteral("icon-static"),
                QStringLiteral("persistence")};
    }

    QStringList GetServerInformation()
    {
        return {QStringLiteral("OWP Shell"), QStringLiteral("OWP"),
                QStringLiteral("1.0"), QStringLiteral("1.2")};
    }

private:
    SystemLauncher *m_launcher = nullptr;
};

SystemLauncher::SystemLauncher(QObject *parent)
    : QObject(parent), m_network(new QNetworkAccessManager(this)),
      m_terminalCwd(QDir::homePath())
{
    ensureTerminal();

    m_systemTimer = new QTimer(this);
    m_systemTimer->setInterval(5000);
    connect(m_systemTimer, &QTimer::timeout, this,
            &SystemLauncher::refreshSystemState);
    refreshSystemState();
    m_systemTimer->start();

    // Export the notification daemon on the session bus.  If another daemon
    // already owns the name we keep working as an in-process notification
    // centre, but we must not hijack its object path.
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.isConnected()) {
        m_dbusServiceRegistered =
                bus.registerService(QStringLiteral("org.freedesktop.Notifications"));
        if (m_dbusServiceRegistered) {
            new NotificationAdaptor(this);
            if (!bus.registerObject(QStringLiteral("/org/freedesktop/Notifications"),
                                    this, QDBusConnection::ExportAdaptors)) {
                bus.unregisterService(
                    QStringLiteral("org.freedesktop.Notifications"));
                m_dbusServiceRegistered = false;
                qWarning("systemLauncher: cannot export notification object: %s",
                         qPrintable(bus.lastError().message()));
            }
        } else {
            qWarning("systemLauncher: notification service already owned: %s",
                     qPrintable(bus.lastError().message()));
        }
    }
}

SystemLauncher::~SystemLauncher()
{
    if (m_dbusServiceRegistered) {
        QDBusConnection bus = QDBusConnection::sessionBus();
        bus.unregisterObject(QStringLiteral("/org/freedesktop/Notifications"));
        bus.unregisterService(QStringLiteral("org.freedesktop.Notifications"));
        m_dbusServiceRegistered = false;
    }
    if (m_pty) {
        owp_pty_destroy(m_pty);
        m_pty = nullptr;
    }
}

QVariantList SystemLauncher::storeCatalog()
{
    return getStoreCatalog();
}

/* ---------------------------------------------------------- notifications */
void SystemLauncher::pushNotification(const QString &appId,
                                      const QString &appName,
                                      const QString &title,
                                      const QString &body)
{
    pushNotificationWithId(appId, appName, title, body, 0);
}

uint SystemLauncher::pushNotificationWithId(const QString &appId,
                                            const QString &appName,
                                            const QString &title,
                                            const QString &body,
                                            uint replacesId)
{
    const quint32 serial = replacesId > 0
            ? replacesId : ++m_notificationSerial;
    if (replacesId > 0 && replacesId > m_notificationSerial)
        m_notificationSerial = replacesId;

    const QString id = QString::number(serial);
    const QString timeStr = QDateTime::currentDateTime()
            .toString(QStringLiteral("HH:mm"));
    emit notificationReceived(id,
                              appId.trimmed().isEmpty()
                                  ? QStringLiteral("system") : appId.trimmed(),
                              appName.trimmed().isEmpty()
                                  ? QStringLiteral("OWP") : appName.trimmed(),
                              title, body, timeStr);
    return serial;
}

/* ---------------------------------------------------------------- helpers */
QString SystemLauncher::configDir() const
{
    QString base = qEnvironmentVariable("XDG_CONFIG_HOME");
    if (base.isEmpty())
        base = QDir::homePath() + QStringLiteral("/.config");
    return base + QStringLiteral("/owp");
}

QString SystemLauncher::dataDir() const
{
    QString base = qEnvironmentVariable("XDG_DATA_HOME");
    if (base.isEmpty())
        base = QDir::homePath() + QStringLiteral("/.local/share");
    return base + QStringLiteral("/owp");
}

QString SystemLauncher::packagesDir() const
{
    return dataDir() + QStringLiteral("/packages");
}

QString SystemLauncher::installedAppsFilePath() const
{
    return dataDir() + QStringLiteral("/installed_apps.json");
}

QJsonArray SystemLauncher::readInstalledApps() const
{
    QFile file(installedAppsFilePath());
    if (!file.open(QIODevice::ReadOnly))
        return QJsonArray();
    QJsonParseError error;
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll(), &error);
    if (error.error != QJsonParseError::NoError)
        return QJsonArray();
    if (document.isArray())
        return document.array();
    if (document.isObject())
        return document.object().value(QStringLiteral("apps")).toArray();
    return QJsonArray();
}

bool SystemLauncher::writeInstalledApps(const QJsonArray &apps)
{
    return writeJsonArrayFile(installedAppsFilePath(), apps);
}

void SystemLauncher::upsertInstalledApp(const QJsonObject &record)
{
    const QString package = record.value(QStringLiteral("packageName")).toString();
    if (package.isEmpty())
        return;
    QJsonArray apps = readInstalledApps();
    bool replaced = false;
    for (int i = 0; i < apps.size(); ++i) {
        if (apps.at(i).toObject().value(QStringLiteral("packageName")).toString()
                == package) {
            apps.replace(i, record);
            replaced = true;
            break;
        }
    }
    if (!replaced)
        apps.append(record);
    if (writeInstalledApps(apps))
        emit installedAppsChanged();
}

bool SystemLauncher::removeInstalledAppRecord(const QString &packageName,
                                               QJsonObject *removed)
{
    QJsonArray apps = readInstalledApps();
    QJsonArray kept;
    bool found = false;
    for (const QJsonValue &value : apps) {
        const QJsonObject record = value.toObject();
        if (record.value(QStringLiteral("packageName")).toString()
                == packageName) {
            found = true;
            if (removed)
                *removed = record;
            continue;
        }
        kept.append(record);
    }
    if (!found)
        return false;
    if (!writeInstalledApps(kept))
        return false;
    emit installedAppsChanged();
    return true;
}

QString SystemLauncher::stateFilePath() const
{
    return configDir() + QStringLiteral("/state.json");
}

QString SystemLauncher::mailFilePath() const
{
    return configDir() + QStringLiteral("/mail.json");
}

QString SystemLauncher::mailAccountsFilePath() const
{
    return configDir() + QStringLiteral("/mail-accounts.json");
}

QString SystemLauncher::fdroidCachePath() const
{
    return QDir::homePath() + QStringLiteral("/.cache/owp/fdroid-index.json");
}

bool SystemLauncher::writeJsonFile(const QString &path, const QJsonObject &object,
                                   bool pretty)
{
    const QByteArray data = (pretty ? QJsonDocument(object).toJson(QJsonDocument::Indented)
                                    : QJsonDocument(object).toJson(QJsonDocument::Compact));
    QByteArray local = path.toUtf8();
    return owp_write_file_atomic(local.constData(), data.constData(),
                                 static_cast<size_t>(data.size()));
}

bool SystemLauncher::writeJsonArrayFile(const QString &path,
                                        const QJsonArray &array)
{
    const QByteArray data = QJsonDocument(array).toJson(QJsonDocument::Indented);
    QByteArray local = path.toUtf8();
    return owp_write_file_atomic(local.constData(), data.constData(),
                                 static_cast<size_t>(data.size()));
}

QJsonObject SystemLauncher::readJsonObjectFile(const QString &path) const
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return QJsonObject();
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
    return document.isObject() ? document.object() : QJsonObject();
}

/* ------------------------------------------------------------ persistence */
QString SystemLauncher::loadState()
{
    QFile file(stateFilePath());
    if (!file.open(QIODevice::ReadOnly))
        return QStringLiteral("{}");
    const QByteArray raw = file.readAll();
    const QJsonDocument document = QJsonDocument::fromJson(raw);
    if (!document.isObject())
        return QStringLiteral("{}");
    return QString::fromUtf8(raw);
}

void SystemLauncher::saveState(const QString &payload)
{
    const QJsonDocument document = QJsonDocument::fromJson(payload.toUtf8());
    if (!document.isObject())
        return;
    if (!writeJsonFile(stateFilePath(), document.object(), true))
        qWarning("systemLauncher: cannot save state");
}

QString SystemLauncher::loadMail()
{
    QFile file(mailFilePath());
    if (!file.open(QIODevice::ReadOnly))
        return QStringLiteral("[]");
    return QString::fromUtf8(file.readAll());
}

bool SystemLauncher::saveMail(const QString &payload)
{
    const QJsonDocument document = QJsonDocument::fromJson(payload.toUtf8());
    if (!document.isArray())
        return false;
    return writeJsonArrayFile(mailFilePath(), document.array());
}

QString SystemLauncher::loadMailAccounts()
{
    QFile file(mailAccountsFilePath());
    if (!file.open(QIODevice::ReadOnly))
        return QStringLiteral("[]");
    return QString::fromUtf8(file.readAll());
}

bool SystemLauncher::saveMailAccounts(const QString &payload)
{
    const QJsonDocument document = QJsonDocument::fromJson(payload.toUtf8());
    if (!document.isArray())
        return false;
    return writeJsonArrayFile(mailAccountsFilePath(), document.array());
}

/* ------------------------------------------------------------------ files */
QString SystemLauncher::homeDirectory()
{
    QString home = QDir::homePath();
    while (home.size() > 1 && home.endsWith(QLatin1Char('/')))
        home.chop(1);
    return home;
}

QVariantList SystemLauncher::listDirectory(const QString &path)
{
    QString target = path.trimmed();
    if (target.isEmpty())
        target = QStringLiteral("~");
    target = expandUserPath(target);
    target = QFileInfo(target).absoluteFilePath();

    QByteArray local = target.toUtf8();
    owp_dir_list *list = owp_list_directory(local.constData());
    if (!list)
        return QVariantList();

    QVariantList entries;
    entries.reserve(static_cast<int>(list->count));
    for (size_t i = 0; i < list->count; ++i) {
        const owp_dir_entry &entry = list->entries[i];
        const QString name = QString::fromUtf8(entry.name);
        QVariantMap item;
        item.insert(QStringLiteral("name"), name);
        item.insert(QStringLiteral("path"), QString::fromUtf8(entry.path));
        item.insert(QStringLiteral("isDir"), entry.is_dir);
        if (entry.is_dir) {
            item.insert(QStringLiteral("sizeText"), QString());
            item.insert(QStringLiteral("ext"), QString());
        } else {
            char *size = owp_format_size(entry.size);
            item.insert(QStringLiteral("sizeText"), ownedString(size));
            item.insert(QStringLiteral("ext"), fileExtension(name));
        }
        item.insert(QStringLiteral("modified"),
                    QDateTime::fromSecsSinceEpoch(entry.mtime)
                        .toString(QStringLiteral("dd.MM.yyyy HH:mm")));
        entries.append(item);
    }
    owp_dir_list_free(list);
    return entries;
}

QString SystemLauncher::readTextFile(const QString &path)
{
    QString target = expandUserPath(path);
    if (!hasExtension(target, textExtensions()))
        return QString();
    QFile file(target);
    if (!file.open(QIODevice::ReadOnly))
        return QString();
    const QByteArray data = file.read(32 * 1024);
    return QString::fromUtf8(data);
}

bool SystemLauncher::deletePath(const QString &path)
{
    const QString target = expandUserPath(path);
    if (target.isEmpty())
        return false;
    QByteArray local = target.toUtf8();
    return owp_delete_path(local.constData());
}

bool SystemLauncher::createFolder(const QString &parentPath,
                                  const QString &folderName)
{
    const QString name = folderName.trimmed();
    const QString parent = expandUserPath(parentPath.trimmed().isEmpty()
                                          ? QStringLiteral("~")
                                          : parentPath.trimmed());
    QByteArray parentLocal = parent.toUtf8();
    QByteArray nameLocal = name.toUtf8();
    return owp_create_folder(parentLocal.constData(), nameLocal.constData());
}

/* ------------------------------------------------------------------ music */
QVariantList SystemLauncher::scanMusicLibrary()
{
    QVariantList tracks;
    const QDir musicDir(QDir::homePath() + QStringLiteral("/Music"));
    if (musicDir.exists()) {
        QDirIterator iterator(musicDir.absolutePath(), QDir::Files,
                              QDirIterator::Subdirectories);
        while (iterator.hasNext()) {
            const QString path = iterator.next();
            if (!hasExtension(path, audioExtensions()))
                continue;
            const QFileInfo info(path);
            const QString relative = musicDir.relativeFilePath(path);
            const QStringList parts = relative.split(QLatin1Char('/'),
                                                     Qt::SkipEmptyParts);
            QString album = QStringLiteral("Music");
            QString artist = QStringLiteral("Unknown Artist");
            if (parts.size() >= 2) {
                album = parts.at(parts.size() - 2);
                artist = parts.size() >= 3 ? parts.at(parts.size() - 3)
                                           : album;
            }
            QVariantMap track;
            track.insert(QStringLiteral("title"), info.completeBaseName());
            track.insert(QStringLiteral("artist"), artist);
            track.insert(QStringLiteral("album"), album);
            track.insert(QStringLiteral("url"),
                         QUrl::fromLocalFile(info.absoluteFilePath()).toString());
            tracks.append(track);
        }
    }

    if (tracks.isEmpty()) {
        const QDir demoDir(QString::fromLatin1(kDemoMusicDir));
        demoDir.mkpath(QStringLiteral("."));
        struct Demo {
            const char *file;
            const char *title;
            QList<double> notes;
        };
        const QList<Demo> demos = {
            {"aurora.wav", "Aurora",
             {261.63, 329.63, 392.00, 523.25, 392.00, 329.63,
              293.66, 349.23, 440.00, 349.23, 293.66, 261.63}},
            {"cobalt.wav", "Cobalt",
             {220.00, 246.94, 277.18, 329.63, 277.18, 246.94,
              196.00, 246.94, 293.66, 246.94, 220.00, 196.00}},
            {"ember.wav", "Ember",
             {174.61, 220.00, 261.63, 349.23, 261.63, 220.00,
              196.00, 233.08, 293.66, 233.08, 196.00, 174.61}},
        };
        for (const Demo &demo : demos) {
            const QString path = demoDir.absoluteFilePath(
                QString::fromLatin1(demo.file));
            if (!QFileInfo::exists(path) && !writeDemoWav(path, demo.notes))
                continue;
            QVariantMap track;
            track.insert(QStringLiteral("title"), QString::fromLatin1(demo.title));
            track.insert(QStringLiteral("artist"), QStringLiteral("OWP Sessions"));
            track.insert(QStringLiteral("album"), QStringLiteral("Demo Sessions"));
            track.insert(QStringLiteral("url"), QUrl::fromLocalFile(path).toString());
            tracks.append(track);
        }
    }

    std::sort(tracks.begin(), tracks.end(),
              [](const QVariant &left, const QVariant &right) {
        const QVariantMap a = left.toMap();
        const QVariantMap b = right.toMap();
        const QString aKey = a.value(QStringLiteral("artist")).toString().toLower()
                + QLatin1Char('\n') + a.value(QStringLiteral("album")).toString().toLower()
                + QLatin1Char('\n') + a.value(QStringLiteral("title")).toString().toLower();
        const QString bKey = b.value(QStringLiteral("artist")).toString().toLower()
                + QLatin1Char('\n') + b.value(QStringLiteral("album")).toString().toLower()
                + QLatin1Char('\n') + b.value(QStringLiteral("title")).toString().toLower();
        return aKey < bKey;
    });
    return tracks;
}

/* --------------------------------------------------------------- pictures */
QVariantList SystemLauncher::scanPicturesLibrary()
{
    QVariantList pictures;
    const QDir picturesDir(QDir::homePath() + QStringLiteral("/Pictures"));
    if (picturesDir.exists()) {
        QDirIterator iterator(picturesDir.absolutePath(), QDir::Files,
                              QDirIterator::Subdirectories);
        while (iterator.hasNext()) {
            const QString path = iterator.next();
            if (!hasExtension(path, pictureExtensions()))
                continue;
            const QFileInfo info(path);
            const QString relative = picturesDir.relativeFilePath(path);
            const QStringList parts = relative.split(QLatin1Char('/'),
                                                     Qt::SkipEmptyParts);
            const QString album = parts.size() >= 2
                    ? parts.at(parts.size() - 2)
                    : QStringLiteral("Camera Roll");
            QVariantMap picture;
            picture.insert(QStringLiteral("name"), info.completeBaseName());
            picture.insert(QStringLiteral("album"), album);
            picture.insert(QStringLiteral("url"),
                           QUrl::fromLocalFile(info.absoluteFilePath()).toString());
            picture.insert(QStringLiteral("path"), info.absoluteFilePath());
            pictures.append(picture);
        }
    }

    if (pictures.isEmpty()) {
        const QDir demoDir(QString::fromLatin1(kDemoPicturesDir));
        demoDir.mkpath(QStringLiteral("."));
        struct Demo {
            const char *file;
            const char *title;
            const char *top;
            const char *bottom;
            const char *accent;
            const char *shape;
        };
        const QList<Demo> demos = {
            {"metro-aurora.jpg", "Aurora", "#04121F", "#0B3C5D",
             "#39D5C8", "#0FA3B1"},
            {"metro-cobalt.jpg", "Cobalt", "#080B24", "#101C58",
             "#5B8CFF", "#2447C9"},
            {"metro-ember.jpg", "Ember", "#1B0700", "#4A1305",
             "#FF9E3D", "#C1440E"},
        };
        for (const Demo &demo : demos) {
            const QString path = demoDir.absoluteFilePath(
                QString::fromLatin1(demo.file));
            if (!QFileInfo::exists(path)) {
                drawDemoPicture(path, QString::fromLatin1(demo.title),
                                QString::fromLatin1(demo.top),
                                QString::fromLatin1(demo.bottom),
                                QString::fromLatin1(demo.accent),
                                QString::fromLatin1(demo.shape));
            }
            if (!QFileInfo::exists(path))
                continue;
            QVariantMap picture;
            picture.insert(QStringLiteral("name"), QString::fromLatin1(demo.title));
            picture.insert(QStringLiteral("album"), QStringLiteral("Demo"));
            picture.insert(QStringLiteral("url"), QUrl::fromLocalFile(path).toString());
            picture.insert(QStringLiteral("path"), path);
            pictures.append(picture);
        }
    }

    std::sort(pictures.begin(), pictures.end(),
              [](const QVariant &left, const QVariant &right) {
        const QVariantMap a = left.toMap();
        const QVariantMap b = right.toMap();
        const QString aKey = a.value(QStringLiteral("album")).toString().toLower()
                + QLatin1Char('\n') + a.value(QStringLiteral("name")).toString().toLower();
        const QString bKey = b.value(QStringLiteral("album")).toString().toLower()
                + QLatin1Char('\n') + b.value(QStringLiteral("name")).toString().toLower();
        return aKey < bKey;
    });
    return pictures;
}

QString SystemLauncher::getNewPhotoPath()
{
    QDir cameraRoll(QDir::homePath() + QStringLiteral("/Pictures/Camera Roll"));
    cameraRoll.mkpath(QStringLiteral("."));
    const QString stamp = QDateTime::currentDateTime()
            .toString(QStringLiteral("yyyyMMdd_HHmmss"));
    QString candidate = cameraRoll.absoluteFilePath(
        QStringLiteral("IMG_%1.jpg").arg(stamp));
    int counter = 1;
    while (QFileInfo::exists(candidate)) {
        candidate = cameraRoll.absoluteFilePath(
            QStringLiteral("IMG_%1_%2.jpg").arg(stamp).arg(counter));
        ++counter;
    }
    return candidate;
}

bool SystemLauncher::saveCroppedImage(const QString &source,
                                      const QString &destination,
                                      int x, int y, int width, int height)
{
    QString sourcePath = source;
    const QUrl sourceUrl(source);
    if (sourceUrl.isLocalFile())
        sourcePath = sourceUrl.toLocalFile();
    QImage image(sourcePath);
    if (image.isNull())
        return false;

    const int left = std::max(0, std::min(x, image.width() - 1));
    const int top = std::max(0, std::min(y, image.height() - 1));
    const int right = std::max(left + 1,
                               std::min(x + width, image.width()));
    const int bottom = std::max(top + 1,
                                std::min(y + height, image.height()));
    const QImage cropped = image.copy(left, top, right - left, bottom - top);

    QString target = destination;
    const QUrl destinationUrl(destination);
    if (destinationUrl.isLocalFile())
        target = destinationUrl.toLocalFile();
    target = expandUserPath(target);
    QDir().mkpath(QFileInfo(target).absolutePath());
    return cropped.save(target);
}

/* ------------------------------------------------------------------- mail */
void SystemLauncher::deliverMailResult(const QString &accountJson, bool success,
                                       const QString &payload)
{
    emit mailAccountResult(accountJson, success, payload);
}

void SystemLauncher::fetchMailAccount(const QString &provider,
                                      const QString &address,
                                      const QString &password)
{
    const QString key = provider.trimmed().toLower();
    const QString email = address.trimmed();
    QJsonObject baseAccount;
    baseAccount.insert(QStringLiteral("provider"), key);
    baseAccount.insert(QStringLiteral("email"), email);
    const QByteArray baseJson = QJsonDocument(baseAccount).toJson(QJsonDocument::Compact);

    QString host;
    QString smtpHost;
    QString display;
    int port = 993;
    if (key == QStringLiteral("gmail")) {
        host = QStringLiteral("imap.gmail.com");
        smtpHost = QStringLiteral("smtp.gmail.com");
        display = QStringLiteral("Gmail");
    } else if (key == QStringLiteral("outlook")) {
        host = QStringLiteral("outlook.office365.com");
        smtpHost = QStringLiteral("smtp.office365.com");
        display = QStringLiteral("Outlook");
    } else {
        deliverMailResult(QString::fromUtf8(baseJson), false,
                          QStringLiteral("unknown-provider"));
        return;
    }
    if (email.isEmpty()) {
        deliverMailResult(QString::fromUtf8(baseJson), false,
                          QStringLiteral("empty-email"));
        return;
    }
    if (password.trimmed().isEmpty()) {
        deliverMailResult(QString::fromUtf8(baseJson), false,
                          QStringLiteral("empty-password"));
        return;
    }

    QJsonObject successAccount = baseAccount;
    successAccount.insert(QStringLiteral("name"), display);
    successAccount.insert(QStringLiteral("imapHost"), host);
    successAccount.insert(QStringLiteral("smtpHost"), smtpHost);
    successAccount.insert(QStringLiteral("lastSync"),
                          QDateTime::currentDateTime()
                              .toString(QStringLiteral("dd.MM.yyyy HH:mm")));
    const QString successJson = QString::fromUtf8(
        QJsonDocument(successAccount).toJson(QJsonDocument::Compact));

    auto *check = new ImapCheck(host, port, email, password,
        [this, baseJson, successJson](bool ok, const QString &payload) {
            deliverMailResult(ok ? successJson : QString::fromUtf8(baseJson),
                              ok, payload);
        }, this);
    check->start();
}

/* ---------------------------------------------------------------- weather */
void SystemLauncher::fetchJson(const QUrl &url, const QByteArray &userAgent,
                               int timeoutMs, JsonCallback callback)
{
    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::UserAgentHeader, userAgent);
    request.setTransferTimeout(timeoutMs);
    QNetworkReply *reply = m_network->get(request);
    connect(reply, &QNetworkReply::finished, this,
            [reply, callback = std::move(callback)]() {
        const QByteArray data = reply->readAll();
        if (reply->error() != QNetworkReply::NoError) {
            const QString message = reply->errorString();
            reply->deleteLater();
            if (callback)
                callback(QJsonObject(), message);
            return;
        }
        QJsonParseError error;
        const QJsonDocument document = QJsonDocument::fromJson(data, &error);
        reply->deleteLater();
        if (error.error != QJsonParseError::NoError || !document.isObject()) {
            if (callback)
                callback(QJsonObject(), QStringLiteral("unexpected response"));
            return;
        }
        if (callback)
            callback(document.object(), QString());
    });
}

void SystemLauncher::fetchForecast(double latitude, double longitude,
                                   const QString &name, const QString &region)
{
    QUrl url(QString::fromLatin1(kForecastUrl));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("latitude"),
                       QString::number(latitude, 'f', 6));
    query.addQueryItem(QStringLiteral("longitude"),
                       QString::number(longitude, 'f', 6));
    query.addQueryItem(QStringLiteral("current"),
                       QStringLiteral("temperature_2m,relative_humidity_2m,"
                                      "apparent_temperature,weather_code,"
                                      "wind_speed_10m,surface_pressure"));
    query.addQueryItem(QStringLiteral("daily"),
                       QStringLiteral("weather_code,temperature_2m_max,"
                                      "temperature_2m_min"));
    query.addQueryItem(QStringLiteral("timezone"), QStringLiteral("auto"));
    url.setQuery(query);

    fetchJson(url, kWeatherUserAgent, 30000,
              [this, latitude, longitude, name, region](
                  const QJsonObject &data, const QString &error) {
        if (!error.isEmpty()) {
            emit weatherError(error);
            return;
        }
        QJsonObject payload;
        payload.insert(QStringLiteral("name"), name);
        payload.insert(QStringLiteral("region"), region);
        payload.insert(QStringLiteral("latitude"), latitude);
        payload.insert(QStringLiteral("longitude"), longitude);
        payload.insert(QStringLiteral("current"),
                       data.value(QStringLiteral("current")).isObject()
                           ? data.value(QStringLiteral("current")).toObject()
                           : QJsonObject());
        payload.insert(QStringLiteral("daily"),
                       data.value(QStringLiteral("daily")).isObject()
                           ? data.value(QStringLiteral("daily")).toObject()
                           : QJsonObject());
        payload.insert(QStringLiteral("timezone"),
                       data.value(QStringLiteral("timezone")).toString());
        emit weatherLoaded(QString::fromUtf8(
            QJsonDocument(payload).toJson(QJsonDocument::Compact)));
    });
}

void SystemLauncher::requestWeatherByCity(const QString &city,
                                          const QString &language)
{
    const QString name = city.trimmed();
    if (name.isEmpty()) {
        emit weatherError(QStringLiteral("empty-city"));
        return;
    }
    QUrl url(QString::fromLatin1(kGeocodeUrl));
    QUrlQuery query;
    query.addQueryItem(QStringLiteral("name"), name);
    query.addQueryItem(QStringLiteral("count"), QStringLiteral("1"));
    query.addQueryItem(QStringLiteral("language"),
                       language.trimmed().split(QLatin1Char('_')).first());
    url.setQuery(query);
    fetchJson(url, kWeatherUserAgent, 30000,
              [this, name](const QJsonObject &data, const QString &error) {
        if (!error.isEmpty()) {
            emit weatherError(error);
            return;
        }
        const QJsonArray results = data.value(QStringLiteral("results")).toArray();
        if (results.isEmpty()) {
            emit weatherError(QStringLiteral("city-not-found"));
            return;
        }
        const QJsonObject result = results.first().toObject();
        const double latitude = result.value(QStringLiteral("latitude")).toDouble();
        const double longitude = result.value(QStringLiteral("longitude")).toDouble();
        QString cityName = result.value(QStringLiteral("name")).toString();
        if (cityName.isEmpty())
            cityName = name;
        QString region = result.value(QStringLiteral("admin1")).toString();
        if (region.isEmpty())
            region = result.value(QStringLiteral("country")).toString();
        fetchForecast(latitude, longitude, cityName, region);
    });
}

void SystemLauncher::requestWeatherByCoords(double latitude, double longitude,
                                            const QString &name,
                                            const QString &region)
{
    fetchForecast(latitude, longitude, name, region);
}

void SystemLauncher::searchCities(const QString &query, const QString &language)
{
    const QString text = query.trimmed();
    if (text.isEmpty()) {
        emit citiesLoaded(QStringLiteral("{\"results\": []}"));
        return;
    }
    QUrl url(QString::fromLatin1(kGeocodeUrl));
    QUrlQuery params;
    params.addQueryItem(QStringLiteral("name"), text);
    params.addQueryItem(QStringLiteral("count"), QStringLiteral("5"));
    params.addQueryItem(QStringLiteral("language"),
                        language.trimmed().split(QLatin1Char('_')).first());
    url.setQuery(params);
    fetchJson(url, kWeatherUserAgent, 30000,
              [this](const QJsonObject &data, const QString &error) {
        if (!error.isEmpty()) {
            emit citiesError(error);
            return;
        }
        QJsonObject payload;
        payload.insert(QStringLiteral("results"),
                       data.value(QStringLiteral("results")).isArray()
                           ? data.value(QStringLiteral("results")).toArray()
                           : QJsonArray());
        emit citiesLoaded(QString::fromUtf8(
            QJsonDocument(payload).toJson(QJsonDocument::Compact)));
    });
}

void SystemLauncher::searchWeatherCity(const QString &query)
{
    const QString text = query.trimmed();
    if (text.isEmpty()) {
        emit weatherCitiesFound(QStringLiteral("{\"results\": []}"));
        return;
    }
    QUrl url(QString::fromLatin1(kGeocodeUrl));
    QUrlQuery params;
    params.addQueryItem(QStringLiteral("name"), text);
    params.addQueryItem(QStringLiteral("count"), QStringLiteral("6"));
    params.addQueryItem(QStringLiteral("language"), QStringLiteral("ru"));
    url.setQuery(params);
    fetchJson(url, kWeatherUserAgent, 30000,
              [this](const QJsonObject &data, const QString &error) {
        if (!error.isEmpty()) {
            emit weatherError(error);
            return;
        }
        QJsonObject payload;
        payload.insert(QStringLiteral("results"),
                       data.value(QStringLiteral("results")).isArray()
                           ? data.value(QStringLiteral("results")).toArray()
                           : QJsonArray());
        emit weatherCitiesFound(QString::fromUtf8(
            QJsonDocument(payload).toJson(QJsonDocument::Compact)));
    });
}

void SystemLauncher::searchMapPlaces(const QString &query, double centerLat,
                                     double centerLon)
{
    const QString text = query.trimmed();
    if (text.isEmpty()) {
        emit mapPlacesFound(QVariantList());
        return;
    }

    QUrl url(QString::fromLatin1(kNominatimUrl));
    QUrlQuery params;
    params.addQueryItem(QStringLiteral("format"), QStringLiteral("jsonv2"));
    params.addQueryItem(QStringLiteral("addressdetails"), QStringLiteral("1"));
    params.addQueryItem(QStringLiteral("limit"), QStringLiteral("12"));
    params.addQueryItem(QStringLiteral("q"), text);

    const bool hasCenter = std::isfinite(centerLat) && std::isfinite(centerLon)
            && !(std::abs(centerLat) < 0.0001
                 && std::abs(centerLon) < 0.0001);
    if (hasCenter) {
        // Bias the search around the visible map centre so nearby shops,
        // museums, monuments and streets rank first.
        const double left = centerLon - 0.8;
        const double top = centerLat + 0.55;
        const double right = centerLon + 0.8;
        const double bottom = centerLat - 0.55;
        params.addQueryItem(QStringLiteral("viewbox"),
                           QStringLiteral("%1,%2,%3,%4")
                               .arg(left, 0, 'f', 5)
                               .arg(top, 0, 'f', 5)
                               .arg(right, 0, 'f', 5)
                               .arg(bottom, 0, 'f', 5));
    }
    url.setQuery(params);

    QString language = QLocale::system().name();
    language.replace(QLatin1Char('_'), QLatin1Char('-'));
    if (language.isEmpty())
        language = QStringLiteral("en");

    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::UserAgentHeader,
                      QByteArray(kMapUserAgent));
    request.setRawHeader("Accept-Language", language.toUtf8());
    request.setTransferTimeout(30000);

    QNetworkReply *reply = m_network->get(request);
    connect(reply, &QNetworkReply::finished, this,
            [this, reply, centerLat, centerLon, hasCenter, text]() {
        const QByteArray data = reply->readAll();
        const QNetworkReply::NetworkError netError = reply->error();
        const QString errorText = reply->errorString();
        reply->deleteLater();
        if (netError != QNetworkReply::NoError) {
            Q_UNUSED(errorText)
            emit mapPlacesFound(QVariantList());
            return;
        }

        QJsonParseError parseError;
        const QJsonDocument document =
                QJsonDocument::fromJson(data, &parseError);
        if (parseError.error != QJsonParseError::NoError
                || !document.isArray()) {
            emit mapPlacesFound(QVariantList());
            return;
        }

        auto distanceKm = [](double lat1, double lon1, double lat2,
                             double lon2) {
            constexpr double kEarthRadiusKm = 6371.0;
            const double dLat = (lat2 - lat1) * M_PI / 180.0;
            const double dLon = (lon2 - lon1) * M_PI / 180.0;
            const double a = std::sin(dLat / 2.0) * std::sin(dLat / 2.0)
                    + std::cos(lat1 * M_PI / 180.0)
                      * std::cos(lat2 * M_PI / 180.0)
                      * std::sin(dLon / 2.0) * std::sin(dLon / 2.0);
            return kEarthRadiusKm * 2.0
                    * std::atan2(std::sqrt(a), std::sqrt(1.0 - a));
        };

        QVariantList results;
        const QJsonArray array = document.array();
        for (const QJsonValue &value : array) {
            const QJsonObject object = value.toObject();
            const double lat = object.value(QStringLiteral("lat")).toString()
                    .toDouble();
            const double lon = object.value(QStringLiteral("lon")).toString()
                    .toDouble();
            if (!std::isfinite(lat) || !std::isfinite(lon))
                continue;

            QString name = object.value(QStringLiteral("name")).toString();
            const QString displayName =
                    object.value(QStringLiteral("display_name")).toString();
            if (name.isEmpty()) {
                name = displayName.section(QLatin1Char(','), 0, 0).trimmed();
            }
            if (name.isEmpty())
                name = text;

            QString category = object.value(QStringLiteral("type")).toString();
            if (category.isEmpty())
                category = object.value(QStringLiteral("class")).toString();
            if (category.isEmpty())
                category = QStringLiteral("place");

            QVariantMap item;
            item.insert(QStringLiteral("name"), name);
            item.insert(QStringLiteral("category"), category);
            item.insert(QStringLiteral("class"),
                        object.value(QStringLiteral("class")).toString());
            item.insert(QStringLiteral("type"),
                        object.value(QStringLiteral("type")).toString());
            item.insert(QStringLiteral("displayName"), displayName);
            item.insert(QStringLiteral("lat"), lat);
            item.insert(QStringLiteral("lon"), lon);
            item.insert(QStringLiteral("distanceKm"), hasCenter
                        ? distanceKm(centerLat, centerLon, lat, lon) : 0.0);
            results.append(item);
        }

        if (hasCenter) {
            std::sort(results.begin(), results.end(),
                      [](const QVariant &left, const QVariant &right) {
                return left.toMap().value(QStringLiteral("distanceKm"))
                        .toDouble()
                        < right.toMap().value(QStringLiteral("distanceKm"))
                                .toDouble();
            });
        }
        emit mapPlacesFound(results);
    });
}

void SystemLauncher::detectWeatherLocation()
{
    // The Settings toggle lives in state.json.  When it is explicitly off we
    // must not query either the GPS or the IP geolocation backends.
    const QJsonObject state = readJsonObjectFile(stateFilePath());
    if (state.contains(QStringLiteral("locationEnabled"))
            && !state.value(QStringLiteral("locationEnabled")).toBool(true)) {
        emit weatherError(QStringLiteral("location-disabled"));
        return;
    }

    // Shared by both backends: publish the fix, persist it and load a forecast.
    auto applyLocation = [this](double latitude, double longitude,
                                const QString &name, const QString &region) {
        if (latitude == 0.0 && longitude == 0.0) {
            emit weatherError(QStringLiteral("location-not-found"));
            return;
        }
        saveWeatherState(name, region, latitude, longitude);
        QJsonObject payload;
        payload.insert(QStringLiteral("name"), name);
        payload.insert(QStringLiteral("region"), region);
        payload.insert(QStringLiteral("latitude"), latitude);
        payload.insert(QStringLiteral("longitude"), longitude);
        emit weatherLocationFound(QString::fromUtf8(
            QJsonDocument(payload).toJson(QJsonDocument::Compact)));
        fetchForecast(latitude, longitude, name, region);
    };

    // Fallback used on desktops without a GPS, or when GeoClue2 is missing,
    // not authorised (no agent) or does not produce a fix in time.
    auto detectByIp = [this, applyLocation]() {
        QUrl url(QStringLiteral("http://ip-api.com/json/?fields=status,city,"
                                "regionName,country,lat,lon"));
        fetchJson(url, kWeatherUserAgent, 20000,
                  [this, applyLocation](const QJsonObject &data,
                                        const QString &error) {
            if (!error.isEmpty()) {
                emit weatherError(error);
                return;
            }
            if (data.value(QStringLiteral("status")).toString()
                    != QStringLiteral("success")) {
                emit weatherError(QStringLiteral("location-not-found"));
                return;
            }
            const double latitude =
                    data.value(QStringLiteral("lat")).toDouble();
            const double longitude =
                    data.value(QStringLiteral("lon")).toDouble();
            QString name = data.value(QStringLiteral("city")).toString().trimmed();
            if (name.isEmpty())
                name = QStringLiteral("My location");
            QString region = data.value(QStringLiteral("regionName")).toString();
            if (region.isEmpty())
                region = data.value(QStringLiteral("country")).toString();
            applyLocation(latitude, longitude, name, region);
        });
    };

    // Prefer a real device fix from the system GeoClue2 service.
    auto *geoclue = new GeoClueClient(
        [this, applyLocation, detectByIp](bool ok, double latitude,
                                          double longitude,
                                          const QString &error) {
            if (ok && !(latitude == 0.0 && longitude == 0.0)) {
                applyLocation(latitude, longitude,
                              QStringLiteral("Device location"), QString());
                return;
            }
            if (!error.isEmpty()) {
                qInfo("systemLauncher: GeoClue2 unavailable (%s), "
                      "falling back to IP geolocation", qPrintable(error));
            }
            detectByIp();
        }, this);
    geoclue->start();
}

void SystemLauncher::saveWeatherState(const QString &name, const QString &region,
                                      double latitude, double longitude)
{
    QJsonObject data = readJsonObjectFile(stateFilePath());
    data.insert(QStringLiteral("weatherCity"), name);
    data.insert(QStringLiteral("weatherRegion"), region);
    data.insert(QStringLiteral("weatherLatitude"), latitude);
    data.insert(QStringLiteral("weatherLongitude"), longitude);
    if (!writeJsonFile(stateFilePath(), data, true))
        qWarning("systemLauncher: cannot save weather location");
}

/* ----------------------------------------------------------------- launch */
void SystemLauncher::launchCommand(const QString &cmd)
{
    const QString command = cleanCommand(cmd);
    if (command.isEmpty())
        return;

    bool started = false;
    if (hasShellMeta(command)) {
        started = QProcess::startDetached(QStringLiteral("sh"),
                                          {QStringLiteral("-c"), command});
    } else {
        QStringList parts = QProcess::splitCommand(command);
        if (parts.isEmpty())
            started = QProcess::startDetached(QStringLiteral("sh"),
                                              {QStringLiteral("-c"), command});
        else
            started = QProcess::startDetached(parts.first(), parts.mid(1));
    }
    if (!started)
        qWarning("systemLauncher: failed to start %s", qPrintable(command));
}

void SystemLauncher::launchApp(const QString &appId)
{
    const QString id = appId.trimmed();
    if (id.isEmpty())
        return;
    if (id.toLower() == QStringLiteral("waydroid"))
        launchCommand(QStringLiteral("waydroid show-full-ui"));
}

/* --------------------------------------------------------------- terminal */
void SystemLauncher::ensureTerminal()
{
    if (m_pty)
        return;
    QByteArray cwd = m_terminalCwd.toLocal8Bit();
    m_pty = owp_pty_create(cwd.constData());
    if (!m_pty)
        return;
    m_terminalNotifier = new QSocketNotifier(owp_pty_fd(m_pty),
                                             QSocketNotifier::Read, this);
    connect(m_terminalNotifier, &QSocketNotifier::activated, this,
            [this](QSocketDescriptor, QSocketNotifier::Type) {
        onTerminalReadable();
    });
}

void SystemLauncher::onTerminalReadable()
{
    if (!m_pty)
        return;
    QByteArray chunk;
    char buffer[4096];
    for (;;) {
        const ssize_t got = owp_pty_read(m_pty, buffer, sizeof(buffer));
        if (got == -2)
            break;
        if (got <= 0)
            break;
        chunk.append(buffer, static_cast<int>(got));
    }
    if (chunk.isEmpty())
        return;
    // Strip ANSI/CSI/OSC escape sequences (bracketed-paste toggles, colours)
    // and carriage returns emitted by interactive programs, so the QML log
    // never shows artefacts such as "^[[?2004l".
    static const QRegularExpression escapeSequences(
        QStringLiteral("\\x1b\\[[0-9;?]*[a-zA-Z]"
                       "|\\x1b\\][^\\x07]*\\x07"
                       "|\\r"));
    QString text = QString::fromLocal8Bit(chunk);
    text.remove(escapeSequences);
    if (!text.isEmpty())
        emit terminalOutput(text, false);
}

void SystemLauncher::changeTerminalDirectory(const QString &target)
{
    QString text = target.trimmed();
    QString path;
    if (text.isEmpty() || text == QStringLiteral("~")) {
        path = QDir::homePath();
    } else {
        path = expandUserPath(text);
        if (!QDir::isAbsolutePath(path))
            path = m_terminalCwd + QLatin1Char('/') + path;
        path = QDir::cleanPath(path);
    }
    if (!QFileInfo(path).isDir()) {
        emit terminalOutput(QStringLiteral("cd: no such file or directory: %1\n")
                                .arg(text), true);
        return;
    }
    m_terminalCwd = path;
    if (m_pty) {
        QByteArray local = path.toLocal8Bit();
        owp_pty_change_dir(m_pty, local.constData());
    }
}

void SystemLauncher::runTerminalCommand(const QString &cmd)
{
    const QString command = cmd.trimmed();
    if (command.isEmpty())
        return;
    const QString lowered = command.toLower();
    if (lowered == QStringLiteral("clear")) {
        emit terminalOutput(QStringLiteral("\f"), false);
        return;
    }
    if (lowered == QStringLiteral("cd")
            || lowered.startsWith(QStringLiteral("cd "))) {
        changeTerminalDirectory(command.mid(2).trimmed());
        return;
    }
    ensureTerminal();
    if (!m_pty) {
        emit terminalOutput(QStringLiteral("terminal is not available\n"), true);
        return;
    }
    QByteArray line = command.toUtf8();
    line.append('\n');
    if (owp_pty_write(m_pty, line.constData(),
                      static_cast<size_t>(line.size())) < 0) {
        emit terminalOutput(QStringLiteral("terminal write failed\n"), true);
    }
}

QString SystemLauncher::getTerminalPrompt()
{
    return QStringLiteral("ventura@owp:~/owp$ ");
}

void SystemLauncher::interruptTerminal()
{
    if (m_pty)
        owp_pty_send_sigint(m_pty);
}

void SystemLauncher::openExternalTerminal()
{
    static const QStringList candidates = {
        QStringLiteral("kitty"), QStringLiteral("alacritty"),
        QStringLiteral("konsole"), QStringLiteral("xfce4-terminal"),
        QStringLiteral("gnome-terminal"), QStringLiteral("xterm")
    };
    for (const QString &candidate : candidates) {
        const QString program = QStandardPaths::findExecutable(candidate);
        if (program.isEmpty())
            continue;
        if (QProcess::startDetached(program, {}, m_terminalCwd))
            return;
        qWarning("systemLauncher: cannot start %s", qPrintable(candidate));
    }
    qWarning("systemLauncher: no GUI terminal found");
}

/* --------------------------------------------------------------- waydroid */
void SystemLauncher::setWaydroidMultiWindow()
{
    QProcess process;
    process.start(QStringLiteral("waydroid"),
                  {QStringLiteral("prop"), QStringLiteral("set"),
                   QStringLiteral("persist.waydroid.multi_windows"),
                   QStringLiteral("true")});
    process.waitForFinished(15000);
}

bool SystemLauncher::waydroidSessionRunning()
{
    QProcess process;
    process.start(QStringLiteral("waydroid"), {QStringLiteral("status")});
    if (!process.waitForFinished(10000))
        return false;
    const QString output = QString::fromLocal8Bit(process.readAllStandardOutput()
                                                  + process.readAllStandardError());
    static const QRegularExpression session(
        QStringLiteral("session\\s*:\\s*(running|active)"),
        QRegularExpression::CaseInsensitiveOption);
    return output.contains(session);
}

void SystemLauncher::startWaydroidSession()
{
    if (!QProcess::startDetached(QStringLiteral("waydroid"),
                                 {QStringLiteral("session"),
                                  QStringLiteral("start")}))
        return;
    for (int i = 0; i < 45; ++i) {
        if (waydroidSessionRunning())
            return;
        QThread::msleep(1000);
    }
}

void SystemLauncher::applyImmersiveMode()
{
    const QList<QStringList> commands = {
        {QStringLiteral("shell"), QStringLiteral("settings"),
         QStringLiteral("put"), QStringLiteral("global"),
         QStringLiteral("policy_control"), QStringLiteral("immersive.full=*")},
        {QStringLiteral("shell"), QStringLiteral("wm"),
         QStringLiteral("overscan"), QStringLiteral("0,0,0,0")}
    };
    for (const QStringList &arguments : commands) {
        QProcess process;
        process.start(QStringLiteral("waydroid"), arguments);
        process.waitForFinished(8000);
    }
}

void SystemLauncher::launchWaydroidApp(const QString &packageName)
{
    const QString package = packageName.trimmed();
    if (package.isEmpty())
        return;
    if (QStandardPaths::findExecutable(QStringLiteral("waydroid")).isEmpty()) {
        qWarning("systemLauncher: waydroid is not installed");
        return;
    }
    setWaydroidMultiWindow();
    if (!waydroidSessionRunning())
        startWaydroidSession();
    if (!waydroidSessionRunning()) {
        qWarning("systemLauncher: Waydroid session did not start");
        return;
    }

    // Match the Android surface to the current shell window instead of
    // falling back to Waydroid's default 1280x720 framebuffer.  The
    // persistent props are applied while the session is running.
    QSize shellSize;
    const QWindowList windows = QGuiApplication::topLevelWindows();
    for (QWindow *window : windows) {
        if (window && window->isVisible()
                && window->width() > 0 && window->height() > 0) {
            shellSize = window->size();
            break;
        }
    }
    if ((!shellSize.isValid() || shellSize.isEmpty())
            && QGuiApplication::primaryScreen()) {
        shellSize = QGuiApplication::primaryScreen()
                ->availableGeometry().size();
    }
    if (shellSize.isValid() && !shellSize.isEmpty()) {
        const int workW = qMax(320, shellSize.width());
        const int workH = qMax(320, shellSize.height() - 88);
        const QList<QPair<QString, int>> sizeProps = {
            {QStringLiteral("persist.waydroid.width"), workW},
            {QStringLiteral("persist.waydroid.height"), workH}
        };
        for (const auto &property : sizeProps) {
            QProcess process;
            process.start(QStringLiteral("waydroid"),
                          {QStringLiteral("prop"), QStringLiteral("set"),
                           property.first, QString::number(property.second)});
            process.waitForFinished(8000);
        }
        QProcess wmSize;
        wmSize.start(QStringLiteral("waydroid"),
                     {QStringLiteral("shell"), QStringLiteral("wm"),
                      QStringLiteral("size"),
                      QStringLiteral("%1x%2").arg(workW).arg(workH)});
        wmSize.waitForFinished(8000);
    }

    setWaydroidMultiWindow();
    applyImmersiveMode();
    if (!QProcess::startDetached(QStringLiteral("waydroid"),
                                 {QStringLiteral("app"), QStringLiteral("launch"),
                                  package}))
        qWarning("systemLauncher: cannot launch %s", qPrintable(package));
}

static void runAndroidShellCmd(const QStringList &androidArgs)
{
    const QString adb = QStandardPaths::findExecutable(QStringLiteral("adb"));
    if (!adb.isEmpty()) {
        QProcess connectProc;
        connectProc.start(adb, {QStringLiteral("connect"), QStringLiteral("127.0.0.1:5555")});
        connectProc.waitForFinished(1500);

        QStringList args = {QStringLiteral("-s"), QStringLiteral("127.0.0.1:5555"),
                            QStringLiteral("shell")};
        args.append(androidArgs);
        if (QProcess::execute(adb, args) == 0)
            return;
    }
    const QString sudo = QStandardPaths::findExecutable(QStringLiteral("sudo"));
    const QString waydroid = QStandardPaths::findExecutable(QStringLiteral("waydroid"));
    if (!sudo.isEmpty() && !waydroid.isEmpty()) {
        QStringList sArgs = {QStringLiteral("-n"), waydroid, QStringLiteral("shell")};
        sArgs.append(androidArgs);
        if (QProcess::startDetached(sudo, sArgs))
            return;
    }
    if (!waydroid.isEmpty()) {
        QStringList wArgs = {QStringLiteral("shell")};
        wArgs.append(androidArgs);
        QProcess::startDetached(waydroid, wArgs);
    }
}

void SystemLauncher::waydroidBack()
{
    runAndroidShellCmd({QStringLiteral("input"), QStringLiteral("keyevent"),
                        QStringLiteral("4")});
}

void SystemLauncher::stopWaydroidApp(const QString &packageName)
{
    const QString package = packageName.trimmed();
    if (package.isEmpty())
        return;
    runAndroidShellCmd({QStringLiteral("am"), QStringLiteral("force-stop"),
                        package});
}

QVariantList SystemLauncher::getInstalledWaydroidPackages()
{
    QVariantList packages;
    QSet<QString> seen;

    /* The persistent registry is authoritative: it survives Waydroid being
     * stopped and it carries the real APK path and on-disk size. */
    const QJsonArray registry = readInstalledApps();
    for (const QJsonValue &value : registry) {
        const QJsonObject record = value.toObject();
        const QString package =
                record.value(QStringLiteral("packageName")).toString();
        if (package.isEmpty() || seen.contains(package)
                || isSystemPackage(package))
            continue;
        seen.insert(package);
        QString id = record.value(QStringLiteral("id")).toString();
        if (id.isEmpty())
            id = QStringLiteral("waydroid:") + package;
        QString label = record.value(QStringLiteral("name")).toString();
        if (label.isEmpty()) {
            const int dot = package.lastIndexOf(QLatin1Char('.'));
            label = dot >= 0 ? package.mid(dot + 1) : package;
        }
        QVariantMap item;
        item.insert(QStringLiteral("id"), id);
        item.insert(QStringLiteral("appId"), id);
        item.insert(QStringLiteral("packageName"), package);
        item.insert(QStringLiteral("name"), label);
        item.insert(QStringLiteral("exec"), package);
        item.insert(QStringLiteral("icon"), QString());
        item.insert(QStringLiteral("kind"), QStringLiteral("android"));
        item.insert(QStringLiteral("version"),
                    record.value(QStringLiteral("version")).toString());
        item.insert(QStringLiteral("sizeBytes"),
                    record.value(QStringLiteral("sizeBytes")).toDouble());
        item.insert(QStringLiteral("apkPath"),
                    record.value(QStringLiteral("apkPath")).toString());
        item.insert(QStringLiteral("installedAt"),
                    record.value(QStringLiteral("installedAt")).toString());
        packages.append(item);
    }

    if (QStandardPaths::findExecutable(QStringLiteral("waydroid")).isEmpty())
        return packages;

    QProcess process;
    process.start(QStringLiteral("waydroid"),
                  {QStringLiteral("app"), QStringLiteral("list")});
    if (!process.waitForFinished(20000)
            || process.exitStatus() != QProcess::NormalExit
            || process.exitCode() != 0)
        return packages;

    const QString output = QString::fromLocal8Bit(process.readAllStandardOutput()
                                                  + process.readAllStandardError());
    static const QRegularExpression linePattern(
        QStringLiteral("^\\s*([A-Za-z][A-Za-z0-9_]*(?:\\.[A-Za-z0-9_]+)+)"
                       "\\s*(?::\\s*(.*))?$"));
    const QStringList lines = output.split(QLatin1Char('\n'));
    for (const QString &rawLine : lines) {
        const QRegularExpressionMatch match = linePattern.match(rawLine.trimmed());
        if (!match.hasMatch())
            continue;
        const QString package = match.captured(1);
        if (seen.contains(package) || isSystemPackage(package))
            continue;
        seen.insert(package);
        QString label = match.captured(2).trimmed();
        if (label.isEmpty()) {
            const int dot = package.lastIndexOf(QLatin1Char('.'));
            label = dot >= 0 ? package.mid(dot + 1) : package;
        }
        QVariantMap item;
        item.insert(QStringLiteral("id"), QStringLiteral("waydroid:") + package);
        item.insert(QStringLiteral("appId"), QStringLiteral("waydroid:") + package);
        item.insert(QStringLiteral("packageName"), package);
        item.insert(QStringLiteral("name"), label);
        item.insert(QStringLiteral("exec"), package);
        item.insert(QStringLiteral("icon"), QString());
        item.insert(QStringLiteral("kind"), QStringLiteral("android"));
        packages.append(item);
    }
    return packages;
}

bool SystemLauncher::uninstallApp(const QString &packageName)
{
    const QString package = packageName.trimmed();
    if (package.isEmpty())
        return false;

    QJsonObject record;
    const bool hadRecord = removeInstalledAppRecord(package, &record);

    QString apkPath = record.value(QStringLiteral("apkPath")).toString();
    if (apkPath.isEmpty())
        apkPath = packagesDir() + QLatin1Char('/') + sanitizePackage(package)
                + QStringLiteral(".apk");
    bool removedFile = false;
    if (QFileInfo::exists(apkPath))
        removedFile = QFile::remove(apkPath);

    bool waydroidRemoved = false;
    if (!QStandardPaths::findExecutable(QStringLiteral("waydroid")).isEmpty()) {
        QProcess process;
        process.start(QStringLiteral("waydroid"),
                      {QStringLiteral("app"), QStringLiteral("remove"),
                       package});
        if (process.waitForFinished(20000)
                && process.exitStatus() == QProcess::NormalExit
                && process.exitCode() == 0)
            waydroidRemoved = true;
    }

    const bool ok = hadRecord || removedFile || waydroidRemoved;
    if (ok) {
        emit installedAppsChanged();
        pushNotification(QStringLiteral("store"),
                         QStringLiteral("OWP Store"),
                         QStringLiteral("Application removed"),
                         package);
    }
    return ok;
}

QVariantMap SystemLauncher::storageInfo()
{
    QVariantMap info;
    unsigned long long total = 0;
    unsigned long long freeBytes = 0;
    unsigned long long available = 0;
    const QByteArray home = QDir::homePath().toUtf8();
    if (!owp_storage_info(home.constData(), &total, &freeBytes, &available))
        return info;

    const unsigned long long used = total > freeBytes ? total - freeBytes : 0;
    info.insert(QStringLiteral("path"), QDir::homePath());
    info.insert(QStringLiteral("totalBytes"),
                QVariant::fromValue<qulonglong>(total));
    info.insert(QStringLiteral("freeBytes"),
                QVariant::fromValue<qulonglong>(freeBytes));
    info.insert(QStringLiteral("availableBytes"),
                QVariant::fromValue<qulonglong>(available));
    info.insert(QStringLiteral("usedBytes"),
                QVariant::fromValue<qulonglong>(used));
    info.insert(QStringLiteral("totalText"),
                ownedString(owp_format_size(static_cast<long long>(total))));
    info.insert(QStringLiteral("freeText"),
                ownedString(owp_format_size(static_cast<long long>(freeBytes))));
    info.insert(QStringLiteral("availableText"),
                ownedString(owp_format_size(static_cast<long long>(available))));
    info.insert(QStringLiteral("usedText"),
                ownedString(owp_format_size(static_cast<long long>(used))));
    return info;
}

void SystemLauncher::installWaydroidApp(const QString &appId,
                                        const QString &packageName,
                                        const QString &apkUrl)
{
    const QString id = (appId.isEmpty() ? packageName : appId).trimmed();
    const QString package = packageName.trimmed();
    if (package.isEmpty()) {
        emit installFinished(id, false, QStringLiteral("missing-package"));
        return;
    }
    if (QStandardPaths::findExecutable(QStringLiteral("waydroid")).isEmpty()) {
        emit installFinished(id, false, QStringLiteral("waydroid-missing"));
        return;
    }

    if (!apkUrl.trimmed().isEmpty()) {
        beginInstall(id, package, apkUrl.trimmed());
        return;
    }
    QString resolved = resolveApkUrl(package);
    if (!resolved.isEmpty()) {
        beginInstall(id, package, resolved);
        return;
    }

    QUrl url(QString::fromLatin1(kFdroidIndexUrl));
    fetchJson(url, kUserAgent, 120000,
              [this, id, package](const QJsonObject &index,
                                  const QString &error) {
        if (!error.isEmpty()) {
            emit installFinished(id, false, QStringLiteral("no-apk"));
            return;
        }
        writeFdroidIndex(index);
        m_fdroidIndex = index;
        m_fdroidIndexLoaded = true;
        m_catalog = buildCatalog(index);
        m_catalogLoaded = true;
        const QString resolvedUrl = resolveApkUrl(package);
        if (resolvedUrl.isEmpty())
            emit installFinished(id, false, QStringLiteral("no-apk"));
        else
            beginInstall(id, package, resolvedUrl);
    });
}

void SystemLauncher::beginInstall(const QString &appId, const QString &package,
                                  const QString &apkUrl)
{
    QDir().mkpath(packagesDir());
    const QString target = packagesDir() + QLatin1Char('/')
            + sanitizePackage(package) + QStringLiteral(".apk");

    emit installProgress(appId, 0, QStringLiteral("preparing"));
    QNetworkRequest request{QUrl(apkUrl)};
    request.setHeader(QNetworkRequest::UserAgentHeader, QByteArray(kUserAgent));
    request.setTransferTimeout(90000);
    QNetworkReply *reply = m_network->get(request);
    emit installProgress(appId, 0, QStringLiteral("connecting"));

    auto lastPercent = std::make_shared<int>(-1);
    connect(reply, &QNetworkReply::downloadProgress, this,
            [this, appId, lastPercent](qint64 received, qint64 total) {
        int percent = 50;
        if (total > 0)
            percent = std::min(95, static_cast<int>(received * 95 / total));
        if (percent != *lastPercent) {
            *lastPercent = percent;
            emit installProgress(appId, percent, QStringLiteral("downloading"));
        }
    });
    connect(reply, &QNetworkReply::finished, this,
            [this, reply, appId, package, target]() {
        const QByteArray data = reply->readAll();
        const QNetworkReply::NetworkError error = reply->error();
        const QString errorText = reply->errorString();
        reply->deleteLater();
        if (error != QNetworkReply::NoError) {
            QFile::remove(target);
            emit installFinished(appId, false, errorText.left(500));
            return;
        }
        QSaveFile file(target);
        if (!file.open(QIODevice::WriteOnly) || file.write(data) != data.size()
                || !file.commit()) {
            QFile::remove(target);
            emit installFinished(appId, false,
                                 QStringLiteral("cannot write APK"));
            return;
        }

        emit installProgress(appId, 97, QStringLiteral("installing"));
        if (!waydroidSessionRunning())
            startWaydroidSession();

        auto *process = new QProcess(this);
        connect(process,
                QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
                this,
                [this, process, appId, package, target](int exitCode,
                                                        QProcess::ExitStatus status) {
            const QString detail = QString::fromLocal8Bit(
                process->readAllStandardError() + process->readAllStandardOutput())
                .trimmed();
            process->deleteLater();
            if (status != QProcess::NormalExit || exitCode != 0) {
                QFile::remove(target);
                emit installFinished(appId, false,
                                     (detail.isEmpty()
                                      ? QStringLiteral("waydroid app install failed")
                                      : detail).left(500));
                return;
            }

            /* Keep the verified APK in ~/.local/share/owp/packages and record
             * its real on-disk size in the persistent registry. */
            QString appName = package;
            QString version;
            for (const QVariant &value : m_catalog) {
                const QVariantMap entry = value.toMap();
                if (entry.value(QStringLiteral("packageName")).toString()
                        == package) {
                    appName = entry.value(QStringLiteral("name")).toString();
                    version = entry.value(QStringLiteral("version")).toString();
                    break;
                }
            }
            if (appName == package) {
                const QJsonArray starters = starterApps();
                for (const QJsonValue &value : starters) {
                    const QJsonObject entry = value.toObject();
                    if (entry.value(QStringLiteral("packageName")).toString()
                            == package) {
                        appName = entry.value(QStringLiteral("name")).toString();
                        break;
                    }
                }
            }

            QJsonObject record;
            record.insert(QStringLiteral("id"), appId);
            record.insert(QStringLiteral("name"), appName);
            record.insert(QStringLiteral("packageName"), package);
            record.insert(QStringLiteral("version"), version);
            record.insert(QStringLiteral("sizeBytes"),
                          QFileInfo(target).size());
            record.insert(QStringLiteral("apkPath"), target);
            record.insert(QStringLiteral("installedAt"),
                          QDateTime::currentDateTimeUtc()
                              .toString(Qt::ISODate));
            upsertInstalledApp(record);

            emit installProgress(appId, 100, QStringLiteral("installed"));
            emit installFinished(appId, true, package);
            pushNotification(QStringLiteral("store"),
                             QStringLiteral("OWP Store"),
                             QStringLiteral("Application installed"),
                             appName);
        });
        process->start(QStringLiteral("waydroid"),
                       {QStringLiteral("app"), QStringLiteral("install"),
                        target});
    });
}

/* ----------------------------------------------------------------- fdroid */
QStringList SystemLauncher::starterPackages() const
{
    QStringList packages;
    const QJsonArray starters = starterApps();
    for (const QJsonValue &value : starters) {
        const QString package = value.toObject()
                .value(QStringLiteral("packageName")).toString();
        if (!package.isEmpty())
            packages.append(package);
    }
    return packages;
}

QJsonObject SystemLauncher::emptyRecord(const QString &package) const
{
    QJsonObject record;
    record.insert(QStringLiteral("appId"), package);
    record.insert(QStringLiteral("packageName"), package);
    record.insert(QStringLiteral("name"), package);
    record.insert(QStringLiteral("developer"), QString());
    record.insert(QStringLiteral("version"), QString());
    record.insert(QStringLiteral("description"), QString());
    record.insert(QStringLiteral("category"), QStringLiteral("other"));
    record.insert(QStringLiteral("size"), 0);
    record.insert(QStringLiteral("apkUrl"), QString());
    record.insert(QStringLiteral("icon"), QString());
    record.insert(QStringLiteral("featured"), false);
    return record;
}

QVariantList SystemLauncher::buildCatalog(const QJsonObject &index) const
{
    QHash<QString, QJsonObject> merged;
    if (!index.isEmpty()) {
        const QJsonObject packages = index.value(QStringLiteral("packages")).toObject();
        const QJsonArray entries = index.value(QStringLiteral("apps")).toArray();
        for (const QJsonValue &value : entries) {
            if (!value.isObject())
                continue;
            const QJsonObject entry = value.toObject();
            const QJsonObject record = recordFromFdroid(entry, packages);
            const QString package = record.value(QStringLiteral("packageName"))
                    .toString();
            if (!package.isEmpty())
                merged.insert(package, record);
        }
    }

    const QJsonArray starters = starterApps();
    for (const QJsonValue &value : starters) {
        const QJsonObject starter = value.toObject();
        const QString package = starter.value(QStringLiteral("packageName"))
                .toString();
        QJsonObject record = merged.value(package);
        if (record.isEmpty())
            record = emptyRecord(package);
        record.insert(QStringLiteral("appId"),
                      starter.value(QStringLiteral("appId")));
        record.insert(QStringLiteral("name"),
                      starter.value(QStringLiteral("name")));
        record.insert(QStringLiteral("developer"),
                      starter.value(QStringLiteral("developer")));
        record.insert(QStringLiteral("summary"),
                      starter.value(QStringLiteral("summary")));
        record.insert(QStringLiteral("description"),
                      starter.value(QStringLiteral("description")));
        record.insert(QStringLiteral("category"),
                      starter.value(QStringLiteral("category")));
        record.insert(QStringLiteral("featured"),
                      starter.value(QStringLiteral("featured")).toBool());
        if (record.value(QStringLiteral("version")).toString().isEmpty())
            record.insert(QStringLiteral("version"), QStringLiteral("latest"));
        merged.insert(package, record);
    }

    QVariantList ordered;
    const QStringList packages = starterPackages();
    for (const QString &package : packages) {
        if (!merged.contains(package))
            continue;
        ordered.append(merged.take(package).toVariantMap());
    }

    QList<QJsonObject> remaining = merged.values();
    std::sort(remaining.begin(), remaining.end(),
              [](const QJsonObject &a, const QJsonObject &b) {
        return a.value(QStringLiteral("name")).toString().toLower()
                < b.value(QStringLiteral("name")).toString().toLower();
    });
    for (const QJsonObject &record : remaining)
        ordered.append(record.toVariantMap());
    return ordered;
}

QString SystemLauncher::localizedFdroidValue(const QJsonObject &entry,
                                             const QString &key) const
{
    const QJsonObject localized = entry.value(QStringLiteral("localized")).toObject();
    static const QStringList codes = {
        QStringLiteral("ru"), QStringLiteral("en-US"), QStringLiteral("en")
    };
    for (const QString &code : codes) {
        const QJsonObject values = localized.value(code).toObject();
        const QString value = values.value(key).toString();
        if (!value.isEmpty())
            return value;
    }
    return entry.value(key).toString();
}

QString SystemLauncher::cleanFdroidText(const QString &value) const
{
    static const QRegularExpression tags(QStringLiteral("<[^>]+>"));
    QString text = value;
    text.remove(tags);
    text.replace(QStringLiteral("&amp;"), QStringLiteral("&"));
    text.replace(QStringLiteral("&lt;"), QStringLiteral("<"));
    text.replace(QStringLiteral("&gt;"), QStringLiteral(">"));
    text.replace(QStringLiteral("&quot;"), QStringLiteral("\""));
    text.replace(QStringLiteral("&#39;"), QStringLiteral("'"));
    text.replace(QStringLiteral("&nbsp;"), QStringLiteral(" "));
    static const QRegularExpression whitespace(QStringLiteral("\\s+"));
    text.replace(whitespace, QStringLiteral(" "));
    return text.trimmed();
}

QString SystemLauncher::displayName(const QString &package,
                                    const QString &rawName) const
{
    QString name = rawName;
    static const QRegularExpression whitespace(QStringLiteral("\\s+"));
    name.replace(whitespace, QStringLiteral(" "));
    name = name.trimmed();
    const QString lowered = name.toLower();
    if (name.isEmpty() || lowered.startsWith(QStringLiteral("com."))
            || lowered.startsWith(QStringLiteral("org."))
            || lowered.startsWith(QStringLiteral("net."))) {
        QString segment = package;
        while (segment.endsWith(QLatin1Char('.')))
            segment.chop(1);
        const int dot = segment.lastIndexOf(QLatin1Char('.'));
        segment = dot >= 0 ? segment.mid(dot + 1) : segment;
        static const QRegularExpression separators(QStringLiteral("[-_]+"));
        segment.replace(separators, QStringLiteral(" "));
        segment = segment.trimmed();
        if (!segment.isEmpty())
            name = segment.left(1).toUpper() + segment.mid(1);
    }
    return name.isEmpty() ? package : name;
}

QJsonObject SystemLauncher::recordFromFdroid(const QJsonObject &entry,
                                             const QJsonObject &packages) const
{
    const QString package = entry.value(QStringLiteral("packageName"))
            .toString().trimmed();
    if (package.isEmpty())
        return QJsonObject();

    QJsonObject latest;
    const QJsonArray versions = packages.value(package).toArray();
    int latestCode = -1;
    for (const QJsonValue &value : versions) {
        if (!value.isObject())
            continue;
        const QJsonObject candidate = value.toObject();
        const int code = candidate.value(QStringLiteral("versionCode")).toInt();
        if (code > latestCode) {
            latestCode = code;
            latest = candidate;
        }
    }

    QString name = displayName(package,
        localizedFdroidValue(entry, QStringLiteral("name")));
    QString summary = cleanFdroidText(
        localizedFdroidValue(entry, QStringLiteral("summary")));
    QString description = cleanFdroidText(
        localizedFdroidValue(entry, QStringLiteral("description")));
    if (description.isEmpty())
        description = summary;
    if (summary.isEmpty())
        summary = description;

    QString author = entry.value(QStringLiteral("authorName")).toString();
    if (author.isEmpty())
        author = entry.value(QStringLiteral("author")).toString();
    QString category = QStringLiteral("other");
    const QJsonValue categoriesValue = entry.value(QStringLiteral("categories"));
    if (categoriesValue.isArray()) {
        const QJsonArray categories = categoriesValue.toArray();
        if (!categories.isEmpty())
            category = categories.first().toString().toLower();
    } else if (categoriesValue.isString()) {
        category = categoriesValue.toString().split(QLatin1Char(',')).first()
                .toLower();
    }

    const QString apkName = latest.value(QStringLiteral("apkName")).toString();
    QString iconName = entry.value(QStringLiteral("icon")).toString();
    QString icon;
    if (iconName.startsWith(QStringLiteral("http"))) {
        icon = iconName;
    } else if (!iconName.isEmpty()) {
        if (iconName.startsWith(QLatin1Char('/')))
            iconName.remove(0, 1);
        icon = QString::fromLatin1(kFdroidRepo) + QStringLiteral("icons-640/")
                + iconName;
    }

    QJsonObject record;
    record.insert(QStringLiteral("appId"), package);
    record.insert(QStringLiteral("packageName"), package);
    record.insert(QStringLiteral("name"), name.left(120));
    record.insert(QStringLiteral("developer"), author.left(120));
    QString version = latest.value(QStringLiteral("versionName")).toString();
    if (version.isEmpty())
        version = entry.value(QStringLiteral("suggestedVersionName")).toString();
    record.insert(QStringLiteral("version"), version);
    record.insert(QStringLiteral("description"), description.left(1800));
    record.insert(QStringLiteral("summary"), summary.left(300));
    record.insert(QStringLiteral("category"), category);
    record.insert(QStringLiteral("size"),
                  latest.value(QStringLiteral("size")).toVariant().toLongLong());
    record.insert(QStringLiteral("apkUrl"),
                  apkName.isEmpty() ? QString()
                                    : QString::fromLatin1(kFdroidRepo) + apkName);
    record.insert(QStringLiteral("icon"), icon);
    record.insert(QStringLiteral("featured"), false);
    return record;
}

QJsonObject SystemLauncher::readFdroidIndex()
{
    if (m_fdroidIndexLoaded)
        return m_fdroidIndex;
    QFile file(fdroidCachePath());
    if (!file.open(QIODevice::ReadOnly))
        return QJsonObject();
    const QJsonDocument document = QJsonDocument::fromJson(file.readAll());
    if (!document.isObject())
        return QJsonObject();
    m_fdroidIndex = document.object();
    m_fdroidIndexLoaded = true;
    return m_fdroidIndex;
}

void SystemLauncher::writeFdroidIndex(const QJsonObject &index)
{
    QDir().mkpath(QFileInfo(fdroidCachePath()).absolutePath());
    QByteArray path = fdroidCachePath().toUtf8();
    const QByteArray data = QJsonDocument(index).toJson(QJsonDocument::Compact);
    owp_write_file_atomic(path.constData(), data.constData(),
                          static_cast<size_t>(data.size()));
}

QVariantList SystemLauncher::getStoreCatalog()
{
    bool stale = false;
    if (!m_catalogLoaded) {
        m_catalog = buildCatalog(readFdroidIndex());
        m_catalogLoaded = true;
        const QFileInfo cache(fdroidCachePath());
        const qint64 age = cache.exists()
                ? cache.lastModified().secsTo(QDateTime::currentDateTime())
                : kFdroidCacheMaxAge + 1;
        stale = age > kFdroidCacheMaxAge;
    }
    if (stale)
        startCatalogRefresh();
    return m_catalog;
}

void SystemLauncher::startCatalogRefresh()
{
    if (m_catalogRefreshing)
        return;
    m_catalogRefreshing = true;
    QUrl url(QString::fromLatin1(kFdroidIndexUrl));
    fetchJson(url, kUserAgent, 120000,
              [this](const QJsonObject &index, const QString &error) {
        if (!error.isEmpty()) {
            qWarning("systemLauncher: F-Droid refresh failed: %s",
                     qPrintable(error));
            m_catalogRefreshing = false;
            return;
        }
        writeFdroidIndex(index);
        m_fdroidIndex = index;
        m_fdroidIndexLoaded = true;
        m_catalog = buildCatalog(index);
        m_catalogLoaded = true;
        m_catalogRefreshing = false;
        emit catalogUpdated();
    });
}

QString SystemLauncher::resolveApkUrl(const QString &package)
{
    if (m_catalogLoaded) {
        for (const QVariant &value : m_catalog) {
            const QVariantMap record = value.toMap();
            if (record.value(QStringLiteral("packageName")).toString() == package) {
                const QString url = record.value(QStringLiteral("apkUrl")).toString();
                if (!url.isEmpty())
                    return url;
            }
        }
    }

    const QJsonObject index = m_fdroidIndexLoaded
            ? m_fdroidIndex : readFdroidIndex();
    if (index.isEmpty())
        return QString();
    const QJsonObject packages = index.value(QStringLiteral("packages")).toObject();
    const QJsonArray entries = index.value(QStringLiteral("apps")).toArray();
    for (const QJsonValue &value : entries) {
        if (!value.isObject())
            continue;
        const QJsonObject entry = value.toObject();
        if (entry.value(QStringLiteral("packageName")).toString() != package)
            continue;
        const QJsonObject record = recordFromFdroid(entry, packages);
        return record.value(QStringLiteral("apkUrl")).toString();
    }
    return QString();
}

/* --------------------------------------------------------- system details */
int SystemLauncher::batteryPercent()
{
    return m_batteryPercent;
}

bool SystemLauncher::batteryCharging() const
{
    return m_batteryCharging;
}

bool SystemLauncher::batterySaver() const
{
    return m_batterySaver;
}

bool SystemLauncher::wifiEnabled() const
{
    return m_wifiEnabled;
}

QString SystemLauncher::wifiSsid() const
{
    return m_wifiSsid;
}

int SystemLauncher::wifiSignal() const
{
    return m_wifiSignal;
}

bool SystemLauncher::mobileDataEnabled() const
{
    return m_mobileDataEnabled;
}

QString SystemLauncher::cellularOperator() const
{
    return m_cellularOperator;
}

int SystemLauncher::cellularBars() const
{
    return m_cellularBars;
}

bool SystemLauncher::bluetoothEnabled() const
{
    return m_bluetoothEnabled;
}

bool SystemLauncher::airplaneMode() const
{
    return m_airplaneMode;
}

bool SystemLauncher::hasHardwareCamera() const
{
    return m_hasHardwareCamera;
}

int SystemLauncher::volumeLevel() const
{
    return m_volumeLevel;
}

bool SystemLauncher::volumeMuted() const
{
    return m_volumeMuted;
}

int SystemLauncher::sensorOrientationAngle()
{
    QDBusInterface proxy(QStringLiteral("net.hadess.SensorProxy"),
                         QStringLiteral("/net/hadess/SensorProxy"),
                         QStringLiteral("net.hadess.SensorProxy"),
                         QDBusConnection::systemBus());
    if (!proxy.isValid())
        return -1;
    const QVariant hasAccelerometer = proxy.property("HasAccelerometer");
    if (!hasAccelerometer.isValid() || !hasAccelerometer.toBool())
        return -1;
    const QString orientation =
            proxy.property("AccelerometerOrientation").toString().toLower();
    if (orientation == QStringLiteral("left-up"))
        return 90;
    if (orientation == QStringLiteral("right-up"))
        return 270;
    return 0;
}

QString SystemLauncher::batteryStatus()
{
    return ownedString(owp_battery_status());
}

QString SystemLauncher::memoryInfo()
{
    return ownedString(owp_memory_info());
}

QString SystemLauncher::cpuInfo()
{
    return ownedString(owp_cpu_info());
}

/* --------------------------------------------------------- live monitoring */
void SystemLauncher::refreshSystemState()
{
    refreshBatteryState();
    const bool camera = owp_has_v4l2_camera();
    if (camera != m_hasHardwareCamera) {
        m_hasHardwareCamera = camera;
        emit hasHardwareCameraChanged();
    }
    if (!systemRadioCommandsAllowed())
        return; // Sandbox: keep the isolated in-process state.
    refreshWifiState();
    refreshCellularState();
    refreshBluetoothState();
}

void SystemLauncher::refreshBatteryState()
{
    const int percent = owp_battery_percent();
    const bool charging = owp_battery_charging();
    if (percent != m_batteryPercent) {
        m_batteryPercent = percent;
        emit batteryPercentChanged();
    }
    if (charging != m_batteryCharging) {
        m_batteryCharging = charging;
        emit batteryChargingChanged();
    }
}

void SystemLauncher::refreshWifiState()
{
    const QString radio = runCommand(QStringLiteral("nmcli"),
                                     {QStringLiteral("radio"),
                                      QStringLiteral("wifi")});
    if (!radio.isEmpty()) {
        const bool enabled = radio.startsWith(QStringLiteral("enabled"),
                                              Qt::CaseInsensitive);
        if (enabled != m_wifiEnabled && !m_airplaneMode) {
            m_wifiEnabled = enabled;
            emit wifiEnabledChanged();
        }
    }

    const QString output = runCommand(
        QStringLiteral("nmcli"),
        {QStringLiteral("-t"), QStringLiteral("-f"),
         QStringLiteral("ACTIVE,SSID,SIGNAL"),
         QStringLiteral("dev"), QStringLiteral("wifi")});
    QString ssid;
    int signal = 0;
    const QStringList lines = output.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (const QString &line : lines) {
        const QStringList fields = splitNmcliFields(line);
        if (fields.size() < 3)
            continue;
        const bool active = fields.at(0) == QStringLiteral("yes")
                || fields.at(0) == QStringLiteral("*");
        if (!active)
            continue;
        ssid = fields.at(1);
        signal = fields.at(2).toInt();
        break;
    }
    if (ssid != m_wifiSsid) {
        m_wifiSsid = ssid;
        emit wifiSsidChanged();
    }
    if (signal != m_wifiSignal) {
        m_wifiSignal = signal;
        emit wifiSignalChanged();
    }
}

void SystemLauncher::refreshCellularState()
{
    static const QRegularExpression modemPattern(QStringLiteral("/Modem/(\\d+)"));
    const QString modems = runCommand(QStringLiteral("mmcli"),
                                      {QStringLiteral("-L")});
    const QRegularExpressionMatch match = modemPattern.match(modems);
    if (match.hasMatch()) {
        const QString modem = match.captured(1);
        const QString status = runCommand(QStringLiteral("mmcli"),
                                          {QStringLiteral("-m"), modem});
        static const QRegularExpression operatorPattern(
            QStringLiteral("operator name\\s*:\\s*(.+)"),
            QRegularExpression::CaseInsensitiveOption);
        static const QRegularExpression signalPattern(
            QStringLiteral("signal quality\\s*:\\s*(\\d+)"),
            QRegularExpression::CaseInsensitiveOption);
        const QRegularExpressionMatch operatorMatch =
            operatorPattern.match(status);
        const QRegularExpressionMatch signalMatch =
            signalPattern.match(status);
        QString name = operatorMatch.hasMatch()
                ? operatorMatch.captured(1).trimmed() : QString();
        if (name.isEmpty())
            name = QStringLiteral("OWP 5G");
        int bars = signalMatch.hasMatch()
                ? std::min(5, std::max(0, (signalMatch.captured(1).toInt() + 24) / 25))
                : 4;
        if (name != m_cellularOperator) {
            m_cellularOperator = name;
            emit cellularOperatorChanged();
        }
        if (bars != m_cellularBars) {
            m_cellularBars = bars;
            emit cellularBarsChanged();
        }
        return;
    }

    /* No ModemManager modem: the Live ISO advertises a virtual 5G link. */
    const bool liveIso = QFileInfo::exists(QStringLiteral("/etc/owp-live-iso"));
    const QString name = liveIso ? QStringLiteral("OWP 5G")
                                 : QStringLiteral("No SIM");
    const int bars = liveIso ? 4 : 0;
    if (name != m_cellularOperator) {
        m_cellularOperator = name;
        emit cellularOperatorChanged();
    }
    if (bars != m_cellularBars) {
        m_cellularBars = bars;
        emit cellularBarsChanged();
    }
}

void SystemLauncher::refreshBluetoothState()
{
    const QString rfkill = runCommand(QStringLiteral("rfkill"),
                                      {QStringLiteral("list"),
                                       QStringLiteral("bluetooth")});
    if (rfkill.isEmpty())
        return;
    const bool blocked = rfkill.contains(QStringLiteral("Soft blocked: yes"))
            || rfkill.contains(QStringLiteral("Hard blocked: yes"));
    const bool enabled = !blocked;
    if (enabled != m_bluetoothEnabled) {
        m_bluetoothEnabled = enabled;
        emit bluetoothEnabledChanged();
    }
}

/* --------------------------------------------------------- radios / capture */
void SystemLauncher::applyWifiRadio(bool enabled)
{
    if (!systemRadioCommandsAllowed())
        return;
    QProcess::startDetached(QStringLiteral("nmcli"),
                            {QStringLiteral("radio"), QStringLiteral("wifi"),
                             enabled ? QStringLiteral("on") : QStringLiteral("off")});
}

void SystemLauncher::applyBluetoothRadio(bool enabled)
{
    if (!systemRadioCommandsAllowed())
        return;
    QProcess::startDetached(QStringLiteral("rfkill"),
                            {enabled ? QStringLiteral("unblock")
                                     : QStringLiteral("block"),
                             QStringLiteral("bluetooth")});
    QProcess::startDetached(QStringLiteral("bluetoothctl"),
                            {QStringLiteral("power"),
                             enabled ? QStringLiteral("on") : QStringLiteral("off")});
}

void SystemLauncher::applyMobileRadio(bool enabled)
{
    if (!systemRadioCommandsAllowed())
        return;
    QProcess::startDetached(QStringLiteral("nmcli"),
                            {QStringLiteral("radio"), QStringLiteral("wwan"),
                             enabled ? QStringLiteral("on") : QStringLiteral("off")});
}

void SystemLauncher::applyAirplaneRadio(bool enabled)
{
    if (!systemRadioCommandsAllowed())
        return;
    QProcess::startDetached(QStringLiteral("nmcli"),
                            {QStringLiteral("radio"), QStringLiteral("all"),
                             enabled ? QStringLiteral("off") : QStringLiteral("on")});
    QProcess::startDetached(QStringLiteral("rfkill"),
                            {enabled ? QStringLiteral("block")
                                     : QStringLiteral("unblock"),
                             QStringLiteral("all")});
}

void SystemLauncher::setWifiEnabled(bool enabled)
{
    if (enabled && m_airplaneMode)
        setAirplaneMode(false);
    if (m_wifiEnabled != enabled) {
        m_wifiEnabled = enabled;
        emit wifiEnabledChanged();
    }
    applyWifiRadio(enabled);
}

void SystemLauncher::setBluetoothEnabled(bool enabled)
{
    if (enabled && m_airplaneMode)
        setAirplaneMode(false);
    if (m_bluetoothEnabled != enabled) {
        m_bluetoothEnabled = enabled;
        emit bluetoothEnabledChanged();
    }
    applyBluetoothRadio(enabled);
}

void SystemLauncher::setMobileDataEnabled(bool enabled)
{
    if (enabled && m_airplaneMode)
        setAirplaneMode(false);
    if (m_mobileDataEnabled != enabled) {
        m_mobileDataEnabled = enabled;
        emit mobileDataEnabledChanged();
    }
    applyMobileRadio(enabled);
}

void SystemLauncher::setAirplaneMode(bool enabled)
{
    if (enabled) {
        if (!m_airplaneMode) {
            m_preAirplaneWifi = m_wifiEnabled;
            m_preAirplaneMobile = m_mobileDataEnabled;
            m_preAirplaneBluetooth = m_bluetoothEnabled;
            m_airplaneMode = true;
            emit airplaneModeChanged();
        }
        if (m_wifiEnabled) {
            m_wifiEnabled = false;
            emit wifiEnabledChanged();
        }
        if (m_mobileDataEnabled) {
            m_mobileDataEnabled = false;
            emit mobileDataEnabledChanged();
        }
        if (m_bluetoothEnabled) {
            m_bluetoothEnabled = false;
            emit bluetoothEnabledChanged();
        }
        applyAirplaneRadio(true);
        return;
    }

    if (m_airplaneMode) {
        m_airplaneMode = false;
        emit airplaneModeChanged();
    }
    if (m_wifiEnabled != m_preAirplaneWifi) {
        m_wifiEnabled = m_preAirplaneWifi;
        emit wifiEnabledChanged();
    }
    if (m_mobileDataEnabled != m_preAirplaneMobile) {
        m_mobileDataEnabled = m_preAirplaneMobile;
        emit mobileDataEnabledChanged();
    }
    if (m_bluetoothEnabled != m_preAirplaneBluetooth) {
        m_bluetoothEnabled = m_preAirplaneBluetooth;
        emit bluetoothEnabledChanged();
    }
    applyAirplaneRadio(false);
    applyWifiRadio(m_wifiEnabled);
    applyMobileRadio(m_mobileDataEnabled);
    applyBluetoothRadio(m_bluetoothEnabled);
}

void SystemLauncher::setVolumeLevel(int level)
{
    level = std::clamp(level, 0, 100);
    if (level == m_volumeLevel && !m_volumeMuted)
        return;
    const bool volumeChanged = level != m_volumeLevel;
    const bool muteChanged = m_volumeMuted;
    m_volumeLevel = level;
    /* Moving the slider while muted restores audible output. */
    m_volumeMuted = false;
    if (volumeChanged)
        emit volumeLevelChanged();
    if (muteChanged)
        emit volumeMutedChanged();
    applySystemVolume();
}

void SystemLauncher::setVolumeMuted(bool muted)
{
    if (muted == m_volumeMuted)
        return;
    m_volumeMuted = muted;
    emit volumeMutedChanged();
    applySystemVolume();
}

void SystemLauncher::applySystemVolume()
{
    if (!systemRadioCommandsAllowed())
        return; // Sandbox: keep the isolated in-process state.

    const int percent = m_volumeMuted ? 0 : m_volumeLevel;
    const QString level = QString::number(percent) + QLatin1Char('%');
    if (!QStandardPaths::findExecutable(QStringLiteral("wpctl")).isEmpty()) {
        QProcess::startDetached(QStringLiteral("wpctl"),
                                {QStringLiteral("set-volume"),
                                 QStringLiteral("@DEFAULT_AUDIO_SINK@"), level});
        if (m_volumeMuted) {
            QProcess::startDetached(QStringLiteral("wpctl"),
                                    {QStringLiteral("set-mute"),
                                     QStringLiteral("@DEFAULT_AUDIO_SINK@"),
                                     QStringLiteral("1")});
        } else {
            QProcess::startDetached(QStringLiteral("wpctl"),
                                    {QStringLiteral("set-mute"),
                                     QStringLiteral("@DEFAULT_AUDIO_SINK@"),
                                     QStringLiteral("0")});
        }
        return;
    }
    if (!QStandardPaths::findExecutable(QStringLiteral("pactl")).isEmpty()) {
        QProcess::startDetached(QStringLiteral("pactl"),
                                {QStringLiteral("set-sink-volume"),
                                 QStringLiteral("@DEFAULT_SINK@"), level});
        QProcess::startDetached(QStringLiteral("pactl"),
                                {QStringLiteral("set-sink-mute"),
                                 QStringLiteral("@DEFAULT_SINK@"),
                                 m_volumeMuted ? QStringLiteral("1")
                                               : QStringLiteral("0")});
    }
}

void SystemLauncher::setBatterySaver(bool enabled)
{
    if (m_batterySaver == enabled)
        return;
    m_batterySaver = enabled;
    /* Inside the OWP image this switches power-profiles-daemon to power-saver
     * and drops the cpufreq governor to powersave.  On a developer desktop the
     * helper refuses to touch the host, but the shell state still updates. */
    owp_apply_power_profile(enabled);
    emit batterySaverChanged();
}

QVariantList SystemLauncher::scanWifiNetworks()
{
    if (!systemRadioCommandsAllowed())
        return demoWifiNetworks();

    const QString output = runCommand(
        QStringLiteral("nmcli"),
        {QStringLiteral("-t"), QStringLiteral("-f"),
         QStringLiteral("ACTIVE,SSID,SIGNAL,SECURITY"),
         QStringLiteral("dev"), QStringLiteral("wifi"),
         QStringLiteral("list"), QStringLiteral("--rescan"), QStringLiteral("yes")},
        15000);
    if (output.isEmpty())
        return demoWifiNetworks();

    QHash<QString, QVariantMap> bySsid;
    const QStringList lines = output.split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    for (const QString &line : lines) {
        const QStringList fields = splitNmcliFields(line);
        if (fields.size() < 3)
            continue;
        const QString ssid = fields.at(1);
        if (ssid.isEmpty())
            continue;
        const int signal = fields.at(2).toInt();
        const bool active = fields.at(0) == QStringLiteral("yes")
                || fields.at(0) == QStringLiteral("*");
        const QString security = fields.size() > 3 ? fields.at(3) : QString();
        const bool secured = !security.isEmpty()
                && security != QStringLiteral("--")
                && security != QStringLiteral("open");
        const auto existing = bySsid.constFind(ssid);
        if (existing != bySsid.constEnd()
                && existing->value(QStringLiteral("signal")).toInt() >= signal)
            continue;
        QVariantMap network;
        network.insert(QStringLiteral("ssid"), ssid);
        network.insert(QStringLiteral("signal"), signal);
        network.insert(QStringLiteral("strength"), signalToStrength(signal));
        network.insert(QStringLiteral("secured"), secured);
        network.insert(QStringLiteral("active"), active);
        bySsid.insert(ssid, network);
        if (active) {
            if (m_wifiSsid != ssid) {
                m_wifiSsid = ssid;
                emit wifiSsidChanged();
            }
            if (m_wifiSignal != signal) {
                m_wifiSignal = signal;
                emit wifiSignalChanged();
            }
        }
    }

    QVariantList networks;
    networks.reserve(bySsid.size());
    for (const QVariantMap &network : bySsid)
        networks.append(network);
    std::sort(networks.begin(), networks.end(),
              [](const QVariant &left, const QVariant &right) {
        return left.toMap().value(QStringLiteral("signal")).toInt()
                > right.toMap().value(QStringLiteral("signal")).toInt();
    });
    return networks.isEmpty() ? demoWifiNetworks() : networks;
}

void SystemLauncher::connectWifi(const QString &ssid, const QString &password)
{
    const QString name = ssid.trimmed();
    if (name.isEmpty()) {
        emit wifiConnectionResult(false,
                                  QStringLiteral("Wi-Fi network name is empty"));
        return;
    }

    if (systemRadioCommandsAllowed()) {
        emitSystemMessage(QStringLiteral("Connecting to %1…").arg(name));

        QStringList arguments = {QStringLiteral("dev"), QStringLiteral("wifi"),
                                 QStringLiteral("connect"), name};
        /* An empty password means an open network: nmcli must not receive a
         * `password` argument in that case. */
        if (!password.isEmpty())
            arguments << QStringLiteral("password") << password;

        auto *process = new QProcess(this);
        process->setProgram(QStringLiteral("nmcli"));
        process->setArguments(arguments);
        connect(process, &QProcess::errorOccurred, this,
                [this, process, name](QProcess::ProcessError error) {
            if (error != QProcess::FailedToStart)
                return;
            const QString message =
                QStringLiteral("Could not start nmcli while connecting to %1")
                    .arg(name);
            emit wifiConnectionResult(false, message);
            emitSystemMessage(message);
            process->deleteLater();
        });
        connect(process, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
                this, [this, process, name](int exitCode,
                                            QProcess::ExitStatus status) {
            const QString output =
                QString::fromLocal8Bit(process->readAllStandardOutput()).trimmed();
            const QString errors =
                QString::fromLocal8Bit(process->readAllStandardError()).trimmed();
            const bool success = status == QProcess::NormalExit && exitCode == 0;
            QString message;
            if (success) {
                message = output.isEmpty()
                        ? QStringLiteral("Connected to %1").arg(name)
                        : output;
                if (!m_wifiEnabled) {
                    m_wifiEnabled = true;
                    emit wifiEnabledChanged();
                }
                if (m_wifiSsid != name) {
                    m_wifiSsid = name;
                    emit wifiSsidChanged();
                }
            } else {
                message = errors.isEmpty()
                        ? QStringLiteral("Could not connect to %1").arg(name)
                        : errors;
            }
            emit wifiConnectionResult(success, message);
            emitSystemMessage(message);
            process->deleteLater();
        });
        process->start();
        return;
    }

    /* Desktop host: never re-configure the developer's network adapters. */
    if (!m_wifiEnabled) {
        m_wifiEnabled = true;
        emit wifiEnabledChanged();
    }
    if (m_wifiSsid != name) {
        m_wifiSsid = name;
        emit wifiSsidChanged();
    }
    if (m_wifiSignal != 72) {
        m_wifiSignal = 72;
        emit wifiSignalChanged();
    }
    const QString message =
        QStringLiteral("Connected to %1 (desktop demo)").arg(name);
    emit wifiConnectionResult(true, message);
}

QVariantList SystemLauncher::scanBluetoothDevices()
{
    if (!systemRadioCommandsAllowed())
        return demoBluetoothDevices();
    if (QStandardPaths::findExecutable(QStringLiteral("bluetoothctl")).isEmpty())
        return QVariantList();

    /* BlueZ only reports nearby devices after a discovery run.  Keep the scan
     * short so the settings page stays responsive, then list the cache. */
    runCommand(QStringLiteral("bluetoothctl"),
               {QStringLiteral("--timeout"), QStringLiteral("5"),
                QStringLiteral("scan"), QStringLiteral("on")},
               7000);

    const QString connectedList = runCommand(
        QStringLiteral("bluetoothctl"),
        {QStringLiteral("devices"), QStringLiteral("Connected")});
    QStringList connectedAddresses;
    for (const QString &line : connectedList.split(QLatin1Char('\n'),
                                                   Qt::SkipEmptyParts)) {
        const QStringList parts = line.trimmed().split(QLatin1Char(' '),
                                                       Qt::SkipEmptyParts);
        if (parts.size() >= 2 && parts.at(0) == QStringLiteral("Device"))
            connectedAddresses.append(parts.at(1));
    }

    const QString output = runCommand(QStringLiteral("bluetoothctl"),
                                      {QStringLiteral("devices")}, 4000);
    QVariantList devices;
    const QStringList lines = output.split(QLatin1Char('\n'),
                                           Qt::SkipEmptyParts);
    for (const QString &line : lines) {
        const QString trimmed = line.trimmed();
        if (!trimmed.startsWith(QStringLiteral("Device ")))
            continue;
        const QString rest = trimmed.mid(7);
        const int separator = rest.indexOf(QLatin1Char(' '));
        const QString address = separator < 0 ? rest : rest.left(separator);
        QString name = separator < 0 ? QString() : rest.mid(separator + 1).trimmed();
        if (address.isEmpty())
            continue;
        if (name.isEmpty())
            name = address;

        const QString info = runCommand(QStringLiteral("bluetoothctl"),
                                        {QStringLiteral("info"), address}, 2500);
        const bool paired = info.contains(QStringLiteral("Paired: yes"));
        const bool connected = connectedAddresses.contains(address)
                || info.contains(QStringLiteral("Connected: yes"));

        QVariantMap device;
        device.insert(QStringLiteral("name"), name);
        device.insert(QStringLiteral("address"), address);
        device.insert(QStringLiteral("mac"), address);
        device.insert(QStringLiteral("paired"), paired);
        device.insert(QStringLiteral("connected"), connected);
        devices.append(device);
    }
    return devices;
}

void SystemLauncher::connectBluetooth(const QString &mac)
{
    const QString address = mac.trimmed();
    if (address.isEmpty())
        return;

    if (systemRadioCommandsAllowed()) {
        if (!m_bluetoothEnabled) {
            m_bluetoothEnabled = true;
            emit bluetoothEnabledChanged();
        }
        emitSystemMessage(QStringLiteral("Connecting Bluetooth device %1…")
                                  .arg(address));
        /* Pair first (a no-op for already paired devices), then connect.  Both
         * steps run asynchronously so the UI never blocks on the BlueZ agent. */
        auto *process = new QProcess(this);
        process->setProgram(QStringLiteral("bluetoothctl"));
        process->setArguments({QStringLiteral("--timeout"), QStringLiteral("20"),
                               QStringLiteral("pair"), address});
        connect(process, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
                this, [this, address](int, QProcess::ExitStatus) {
            auto *connectProcess = new QProcess(this);
            connectProcess->setProgram(QStringLiteral("bluetoothctl"));
            connectProcess->setArguments({QStringLiteral("--timeout"),
                                          QStringLiteral("20"),
                                          QStringLiteral("connect"), address});
            connect(connectProcess,
                    QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
                    this, [this, connectProcess, address](int exitCode,
                                                         QProcess::ExitStatus status) {
                const QString output = QString::fromLocal8Bit(
                    connectProcess->readAllStandardOutput()).trimmed();
                const QString errors = QString::fromLocal8Bit(
                    connectProcess->readAllStandardError()).trimmed();
                const bool success = status == QProcess::NormalExit
                        && exitCode == 0
                        && !output.contains(QStringLiteral("Failed"))
                        && !output.contains(QStringLiteral("not available"));
                QString message;
                if (success) {
                    message = QStringLiteral("Bluetooth device %1 connected")
                                      .arg(address);
                } else if (!errors.isEmpty()) {
                    message = errors;
                } else if (!output.isEmpty()) {
                    message = output;
                } else {
                    message = QStringLiteral("Could not connect Bluetooth device %1")
                                      .arg(address);
                }
                emitSystemMessage(message);
                connectProcess->deleteLater();
            });
            connectProcess->start();
        });
        process->start();
        return;
    }

    /* Desktop host: emulate a successful pairing without touching BlueZ. */
    if (!m_bluetoothEnabled) {
        m_bluetoothEnabled = true;
        emit bluetoothEnabledChanged();
    }
    emitSystemMessage(QStringLiteral("Bluetooth device %1 connected (desktop demo)")
                              .arg(address));
}

void SystemLauncher::emitSystemMessage(const QString &message)
{
    emit systemMessage(message);
}

QString SystemLauncher::saveScreenshotPath()
{
    QDir screenshots(QDir::homePath()
                     + QStringLiteral("/Pictures/Screenshots"));
    screenshots.mkpath(QStringLiteral("."));
    const QString stamp = QDateTime::currentDateTime()
            .toString(QStringLiteral("yyyyMMdd_HHmmss"));
    return screenshots.absoluteFilePath(
        QStringLiteral("Screenshot_%1.png").arg(stamp));
}

/* ---------------------------------------------------- power management */
void SystemLauncher::powerOff()
{
    if (!systemRadioCommandsAllowed()) {
        /* Never power off the developer's desktop while testing the shell. */
        emitSystemMessage(QStringLiteral(
            "Sandbox mode: closing the OWP shell instead of powering off this PC."));
        QTimer::singleShot(400, []() { QCoreApplication::quit(); });
        return;
    }
    // Prefer systemctl; fall back to loginctl when systemd is unavailable.
    if (!QProcess::startDetached(QStringLiteral("systemctl"),
                                 {QStringLiteral("poweroff")})) {
        if (!QProcess::startDetached(QStringLiteral("loginctl"),
                                     {QStringLiteral("poweroff")}))
            emitSystemMessage(QStringLiteral("Failed to power off the system."));
    }
}

void SystemLauncher::rebootSystem()
{
    if (!systemRadioCommandsAllowed()) {
        emitSystemMessage(QStringLiteral(
            "Sandbox mode: restarting the OWP shell instead of rebooting this PC."));
        QTimer::singleShot(400, this, []() {
            const QString executable = QCoreApplication::applicationFilePath();
            QStringList arguments = QCoreApplication::arguments();
            if (!arguments.isEmpty())
                arguments.removeFirst();
            QProcess::startDetached(executable, arguments);
            QCoreApplication::quit();
        });
        return;
    }
    if (!QProcess::startDetached(QStringLiteral("systemctl"),
                                 {QStringLiteral("reboot")})) {
        if (!QProcess::startDetached(QStringLiteral("loginctl"),
                                     {QStringLiteral("reboot")}))
            emitSystemMessage(QStringLiteral("Failed to reboot the system."));
    }
}

#include "SystemLauncher.moc"
