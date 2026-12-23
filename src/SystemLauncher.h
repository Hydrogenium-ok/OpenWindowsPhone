#ifndef OWP_SYSTEMLAUNCHER_H
#define OWP_SYSTEMLAUNCHER_H

#include <QJsonArray>
#include <QJsonObject>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <functional>

struct owp_pty;
class QNetworkAccessManager;
class QSocketNotifier;
class QTimer;
class QUrl;

/*! QML-facing backend for the OWP Metro Shell.
 *
 *  The public surface is a 1:1 port of the old main.py SystemLauncher:
 *  every slot, signal and the storeCatalog property keeps the same name,
 *  argument order and JSON payload shape.
 */
class SystemLauncher : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList storeCatalog READ storeCatalog NOTIFY catalogUpdated)

    /* Single live source of truth for the status bar, action centre and
     * settings app.  Every value is refreshed from the real Linux devices in
     * system mode and from an isolated in-process state on a desktop host. */
    Q_PROPERTY(int batteryPercent READ batteryPercent NOTIFY batteryPercentChanged)
    Q_PROPERTY(bool batteryCharging READ batteryCharging NOTIFY batteryChargingChanged)
    Q_PROPERTY(bool batterySaver READ batterySaver NOTIFY batterySaverChanged)
    Q_PROPERTY(bool wifiEnabled READ wifiEnabled NOTIFY wifiEnabledChanged)
    Q_PROPERTY(QString wifiSsid READ wifiSsid NOTIFY wifiSsidChanged)
    Q_PROPERTY(int wifiSignal READ wifiSignal NOTIFY wifiSignalChanged)
    Q_PROPERTY(bool mobileDataEnabled READ mobileDataEnabled NOTIFY mobileDataEnabledChanged)
    Q_PROPERTY(QString cellularOperator READ cellularOperator NOTIFY cellularOperatorChanged)
    Q_PROPERTY(int cellularBars READ cellularBars NOTIFY cellularBarsChanged)
    Q_PROPERTY(bool bluetoothEnabled READ bluetoothEnabled NOTIFY bluetoothEnabledChanged)
    Q_PROPERTY(bool airplaneMode READ airplaneMode NOTIFY airplaneModeChanged)
    Q_PROPERTY(bool hasHardwareCamera READ hasHardwareCamera NOTIFY hasHardwareCameraChanged)
    Q_PROPERTY(int volumeLevel READ volumeLevel WRITE setVolumeLevel NOTIFY volumeLevelChanged)
    Q_PROPERTY(bool volumeMuted READ volumeMuted WRITE setVolumeMuted NOTIFY volumeMutedChanged)

public:
    explicit SystemLauncher(QObject *parent = nullptr);
    ~SystemLauncher() override;

    QVariantList storeCatalog();

signals:
    void installProgress(const QString &appId, int percent, const QString &status);
    void installFinished(const QString &appId, bool success, const QString &message);
    void catalogUpdated();
    void terminalOutput(const QString &text, bool isError);
    void weatherLoaded(const QString &json);
    void weatherError(const QString &message);
    void citiesLoaded(const QString &json);
    void citiesError(const QString &message);
    void weatherCitiesFound(const QString &json);
    void mapPlacesFound(QVariantList results);
    void weatherLocationFound(const QString &json);
    void mailAccountResult(const QString &accountJson, bool success,
                           const QString &payload);
    /* A single notification bus used by the shell and by external programs.
     * The payload is also what ActionCenter.qml renders and what the toast
     * banner shows; D-Bus Notify() emits the same signal. */
    void notificationReceived(const QString &id, const QString &appId,
                              const QString &appName, const QString &title,
                              const QString &body, const QString &timeStr);

    void batteryPercentChanged();
    void batteryChargingChanged();
    void batterySaverChanged();
    void wifiEnabledChanged();
    void wifiSsidChanged();
    void wifiSignalChanged();
    void mobileDataEnabledChanged();
    void cellularOperatorChanged();
    void cellularBarsChanged();
    void bluetoothEnabledChanged();
    void airplaneModeChanged();
    void hasHardwareCameraChanged();
    void volumeLevelChanged();
    void volumeMutedChanged();
    void installedAppsChanged();
    /* Result of a real (Live ISO) or emulated (desktop) Wi-Fi connection. */
    void wifiConnectionResult(bool success, const QString &message);
    /* User-visible feedback for actions that cannot touch the host machine. */
    void systemMessage(const QString &message);

public slots:
    // state / mail persistence
    QString loadState();
    void saveState(const QString &payload);
    QString loadMail();
    bool saveMail(const QString &payload);
    QString loadMailAccounts();
    bool saveMailAccounts(const QString &payload);

    // files and media
    QString homeDirectory();
    QVariantList listDirectory(const QString &path);
    QString readTextFile(const QString &path);
    bool deletePath(const QString &path);
    bool createFolder(const QString &parentPath, const QString &folderName);
    QVariantList scanMusicLibrary();
    QVariantList scanPicturesLibrary();
    QString getNewPhotoPath();
    bool saveCroppedImage(const QString &source, const QString &destination,
                          int x, int y, int width, int height);

    // mail
    void fetchMailAccount(const QString &provider, const QString &address,
                          const QString &password);

    // weather
    void requestWeatherByCity(const QString &city, const QString &language);
    void requestWeatherByCoords(double latitude, double longitude,
                                const QString &name, const QString &region);
    void searchCities(const QString &query, const QString &language);
    void searchWeatherCity(const QString &query);
    Q_INVOKABLE void searchMapPlaces(const QString &query, double centerLat,
                                     double centerLon);
    void detectWeatherLocation();

    // launching
    void launchCommand(const QString &cmd);
    void launchApp(const QString &appId);
    void runTerminalCommand(const QString &cmd);
    QString getTerminalPrompt();
    void openExternalTerminal();
    void interruptTerminal();

    // Waydroid / F-Droid store
    void installWaydroidApp(const QString &appId, const QString &packageName,
                            const QString &apkUrl);
    void launchWaydroidApp(const QString &packageName);
    Q_INVOKABLE void waydroidBack();
    Q_INVOKABLE void stopWaydroidApp(const QString &packageName);
    QVariantList getInstalledWaydroidPackages();
    QVariantList getStoreCatalog();
    Q_INVOKABLE bool uninstallApp(const QString &packageName);
    Q_INVOKABLE QVariantMap storageInfo();

    // real Linux system information
    int batteryPercent();
    bool batteryCharging() const;
    bool batterySaver() const;
    bool wifiEnabled() const;
    QString wifiSsid() const;
    int wifiSignal() const;
    bool mobileDataEnabled() const;
    QString cellularOperator() const;
    int cellularBars() const;
    bool bluetoothEnabled() const;
    bool airplaneMode() const;
    bool hasHardwareCamera() const;
    int volumeLevel() const;
    bool volumeMuted() const;
    /* Returns 0/90/270 from iio-sensor-proxy, or -1 when no sensor exists. */
    Q_INVOKABLE int sensorOrientationAngle();
    QString batteryStatus();
    QString memoryInfo();
    QString cpuInfo();

    // radio / wireless toggles
    Q_INVOKABLE void setWifiEnabled(bool enabled);
    Q_INVOKABLE void setBluetoothEnabled(bool enabled);
    Q_INVOKABLE void setMobileDataEnabled(bool enabled);
    Q_INVOKABLE void setAirplaneMode(bool enabled);
    Q_INVOKABLE void setBatterySaver(bool enabled);
    void setVolumeLevel(int level);
    void setVolumeMuted(bool muted);
    Q_INVOKABLE QVariantList scanWifiNetworks();
    Q_INVOKABLE void connectWifi(const QString &ssid, const QString &password);

    // Bluetooth discovery / pairing
    Q_INVOKABLE QVariantList scanBluetoothDevices();
    Q_INVOKABLE void connectBluetooth(const QString &mac);

    // notifications
    Q_INVOKABLE void pushNotification(const QString &appId,
                                      const QString &appName,
                                      const QString &title,
                                      const QString &body);
    /* Same as pushNotification(), but returns the numeric id exposed to
     * org.freedesktop.Notifications clients such as notify-send. */
    uint pushNotificationWithId(const QString &appId, const QString &appName,
                                const QString &title, const QString &body,
                                uint replacesId = 0);

    // screenshots
    Q_INVOKABLE QString saveScreenshotPath();

    // OS power management
    Q_INVOKABLE void powerOff();
    Q_INVOKABLE void rebootSystem();

private:
    using JsonCallback = std::function<void(const QJsonObject &, const QString &)>;

    QString configDir() const;
    QString dataDir() const;
    QString packagesDir() const;
    QString installedAppsFilePath() const;
    QString stateFilePath() const;
    QString mailFilePath() const;
    QString mailAccountsFilePath() const;
    QString fdroidCachePath() const;

    QJsonArray readInstalledApps() const;
    bool writeInstalledApps(const QJsonArray &apps);
    void upsertInstalledApp(const QJsonObject &record);
    bool removeInstalledAppRecord(const QString &packageName,
                                  QJsonObject *removed = nullptr);

    bool writeJsonFile(const QString &path, const QJsonObject &object,
                       bool pretty);
    bool writeJsonArrayFile(const QString &path, const QJsonArray &array);
    QJsonObject readJsonObjectFile(const QString &path) const;

    void fetchJson(const QUrl &url, const QByteArray &userAgent,
                   int timeoutMs, JsonCallback callback);
    void fetchForecast(double latitude, double longitude,
                       const QString &name, const QString &region);
    void saveWeatherState(const QString &name, const QString &region,
                          double latitude, double longitude);

    void startCatalogRefresh();
    QStringList starterPackages() const;
    QVariantList buildCatalog(const QJsonObject &index) const;
    QJsonObject recordFromFdroid(const QJsonObject &entry,
                                 const QJsonObject &packages) const;
    QJsonObject emptyRecord(const QString &package) const;
    QString localizedFdroidValue(const QJsonObject &entry,
                                 const QString &key) const;
    QString cleanFdroidText(const QString &value) const;
    QString displayName(const QString &package, const QString &rawName) const;
    QJsonObject readFdroidIndex();
    void writeFdroidIndex(const QJsonObject &index);
    QString resolveApkUrl(const QString &package);
    void beginInstall(const QString &appId, const QString &package,
                      const QString &apkUrl);
    void setWaydroidMultiWindow();
    bool waydroidSessionRunning();
    void startWaydroidSession();
    void applyImmersiveMode();

    void ensureTerminal();
    void onTerminalReadable();
    void changeTerminalDirectory(const QString &target);

    void deliverMailResult(const QString &accountJson, bool success,
                           const QString &payload);

    // live system monitor
    void refreshSystemState();
    void refreshBatteryState();
    void refreshWifiState();
    void refreshCellularState();
    void refreshBluetoothState();
    void applyWifiRadio(bool enabled);
    void applyBluetoothRadio(bool enabled);
    void applyMobileRadio(bool enabled);
    void applyAirplaneRadio(bool enabled);
    void applySystemVolume();
    void emitSystemMessage(const QString &message);

    QNetworkAccessManager *m_network = nullptr;
    QVariantList m_catalog;
    bool m_catalogLoaded = false;
    bool m_catalogRefreshing = false;
    QJsonObject m_fdroidIndex;
    bool m_fdroidIndexLoaded = false;

    owp_pty *m_pty = nullptr;
    QSocketNotifier *m_terminalNotifier = nullptr;
    QString m_terminalCwd;

    QTimer *m_systemTimer = nullptr;
    int m_batteryPercent = 100;
    bool m_batteryCharging = true;
    bool m_batterySaver = false;
    bool m_wifiEnabled = true;
    QString m_wifiSsid;
    int m_wifiSignal = 0;
    bool m_mobileDataEnabled = true;
    QString m_cellularOperator = QStringLiteral("OWP 5G");
    int m_cellularBars = 4;
    bool m_bluetoothEnabled = false;
    bool m_airplaneMode = false;
    bool m_hasHardwareCamera = false;
    int m_volumeLevel = 50;
    bool m_volumeMuted = false;

    // Notification bus / org.freedesktop.Notifications server.
    quint32 m_notificationSerial = 0;
    bool m_dbusServiceRegistered = false;

    // Radio state captured before airplane mode was switched on.
    bool m_preAirplaneWifi = true;
    bool m_preAirplaneMobile = true;
    bool m_preAirplaneBluetooth = false;
};

#endif // OWP_SYSTEMLAUNCHER_H
