// SmartHatch ESP32 v2 - fixed hardware/network constants.
//
// Operational settings (batch, profile, setpoints) come from the device-settings
// endpoint and are cached in NVS. Device identity (device_id, device_key,
// base_url, anon_key, batch_id) comes from the self-hosted setup portal and is
// stored in NVS namespace "smarthatch". There is deliberately no compile-time
// WiFi or device-key fallback.
#pragma once

#include <stdint.h>

#include "settings_model.h"

#if __has_include("secrets.h")
#include "secrets.h"
#endif

// ---------------------------------------------------------------------------
// Identity
// ---------------------------------------------------------------------------
// Reported to the cloud as firmware_version (<= 64 chars). It names both
// images because the pair is flashed together; keep it in step with the Uno
// banner in docs/firmware/arduino-smarthatch/src/main.cpp.
static constexpr char kFirmwareVersion[] = "uno-1.1.0+esp32-v2-1.1.0";

// ---------------------------------------------------------------------------
// Pins (ESP32 DevKit). UART2 is the Uno link; 9600 8N1.
// ---------------------------------------------------------------------------
static constexpr int kPinI2cSda = 21;
static constexpr int kPinI2cScl = 22;
static constexpr int kPinUartRx = 16;  // from Uno A3 through the 1k/2k divider
static constexpr int kPinUartTx = 17;  // to Uno A0
static constexpr int kPinStatusLed = 2;
static constexpr bool kStatusLedActiveHigh = true;
static constexpr int kPinProvisionButton = 0;  // BOOT button on most devkits
static constexpr bool kProvisionButtonActiveLow = true;

// Set a pin to -1 to disable it.
static constexpr int kUartBaud = 9600;
static constexpr int kUsbBaud = 115200;

// ---------------------------------------------------------------------------
// NVS (namespace and keys must stay <= 15 characters)
// ---------------------------------------------------------------------------
static constexpr char kPrefsNamespace[] = "smarthatch";
static constexpr char kNvsWifiSsid[] = "wifi_ssid";
static constexpr char kNvsWifiPass[] = "wifi_pass";
static constexpr char kNvsDeviceId[] = "device_id";
static constexpr char kNvsDeviceKey[] = "device_key";
static constexpr char kNvsBaseUrl[] = "base_url";
static constexpr char kNvsAnonKey[] = "anon_key";
static constexpr char kNvsBatchId[] = "batch_id";
static constexpr char kNvsProvisioned[] = "provisioned";
static constexpr char kNvsSettingsJson[] = "settings_json";
static constexpr char kNvsBootCount[] = "boot_count";

// ---------------------------------------------------------------------------
// Endpoints (appended to the provisioned base URL)
// ---------------------------------------------------------------------------
static constexpr char kIngestPath[] = "/functions/v1/sensor-ingest";
static constexpr char kSettingsPath[] = "/functions/v1/device-settings";
static constexpr char kSettingsRequestBody[] = "{\"schema_version\":1}";

// ---------------------------------------------------------------------------
// Limits and timing
// ---------------------------------------------------------------------------
static constexpr int kDeviceKeyMinLength = 32;
static constexpr int kDeviceKeyMaxLength = 512;
static constexpr int kAnonKeyMinLength = 20;
static constexpr int kAnonKeyMaxLength = 512;
static constexpr int kBaseUrlMaxLength = 200;
static constexpr int kDeviceIdMaxLength = 128;
static constexpr int kBatchIdMaxLength = 19;

static constexpr uint32_t kHttpConnectTimeoutMs = 5000;
static constexpr uint32_t kHttpTimeoutMs = 10000;
static constexpr uint32_t kWifiRetryBaseMs = 5000;
static constexpr uint32_t kWifiRetryMaxMs = 60000;
static constexpr uint32_t kPortalFallbackAfterMs = 300000;  // 5 min, first boot only
static constexpr uint32_t kPortalJoinTimeoutMs = 20000;
static constexpr uint32_t kPortalJoinQuickFailMs = 6000;
static constexpr uint32_t kPortalTimeWaitMs = 15000;
static constexpr uint32_t kPortalSuccessRestartMs = 3000;
// A provisioned unit closes a portal that was opened manually after 30 min of
// no activity. An unprovisioned unit never closes it: setup is still required
// and a timeout only makes a half-configured unit look dead.
static constexpr uint32_t kPortalIdleTimeoutMs = 1800000;
static constexpr uint32_t kPortalButtonHoldMs = 5000;
static constexpr uint32_t kProvisionButtonGraceMs = 3000;
static constexpr uint32_t kScanTimeoutMs = 12000;
static constexpr uint32_t kScanRetryMs = 2000;

// ---------------------------------------------------------------------------
// Provisioning AP
// ---------------------------------------------------------------------------
// A fixed channel, modem sleep off and a bounded client count keep the setup
// AP usable. The channel moves only while the STA join test runs: one radio
// cannot serve the AP on one channel and the router on another.
static constexpr int kPortalApChannel = 6;
static constexpr int kPortalApMaxClients = 4;
static constexpr uint32_t kPortalApHealthCheckMs = 15000;
// Let the 303/polling response leave the socket before the radio re-tunes.
static constexpr uint32_t kPortalSaveDelayMs = 600;
static constexpr uint32_t kPortalResetRestartMs = 1500;
// Shorter setup-request timeouts bound how long the portal handlers are
// starved while a credential check runs.
static constexpr uint32_t kPortalHttpConnectTimeoutMs = 5000;
static constexpr uint32_t kPortalHttpTimeoutMs = 8000;
// A passive per-channel budget keeps a scan near 1.5 s instead of 12 s, which
// limits how long AP clients are starved of beacons.
static constexpr uint32_t kScanMaxMsPerChannel = 120;
static constexpr uint32_t kScanMinIntervalMs = 5000;
// After a USB serial WIFI/PROV command, keep the AP down this long so the STA
// join is not competing with portal clients and the operator can paste PROV.
static constexpr uint32_t kSerialProvisionQuietMs = 300000;

static constexpr uint32_t kSntpRetryMs = 60000;
static constexpr uint32_t kSntpResyncMs = 6UL * 3600UL * 1000UL;
static constexpr uint32_t kRtcRecheckMs = 60000;
static constexpr uint32_t kRtcMaxAdjustDeltaS = 5;

// A clock is trusted only above this epoch: 2025-01-01T00:00:00Z. Anything
// older is a blank DS1307 or a failed upload, never a measurement time.
static constexpr uint32_t kMinValidEpoch = 1735689600UL;

static constexpr uint32_t kRtcSendIntervalMs = 5000;
static constexpr uint32_t kEggSendIntervalMs = 30000;
static constexpr uint32_t kCfgRetryIntervalMs = 10000;
static constexpr uint8_t kCfgMaxErrRetries = 3;

static constexpr uint32_t kReadingStaleMs = 90000;
static constexpr uint32_t kReadingStaleReportMs = 300000;
static constexpr uint32_t kFaultSampleMinIntervalMs = 60000;

static constexpr int kSampleQueueSize = 8;
static constexpr uint32_t kIngestRetryBaseMs = 5000;
static constexpr uint32_t kIngestRetryMaxMs = 300000;
// At most one ingest attempt (and one new queued sample) per 60 s, so the
// 30 s Uno reading stream cannot fill the 8-slot queue faster than it drains.
static constexpr uint32_t kIngestMinIntervalMs = 60000;
static constexpr uint32_t kSettingsRetryBaseMs = 5000;
static constexpr uint32_t kSettingsRetryMaxMs = 300000;

static constexpr uint32_t kStatusPrintIntervalMs = 30000;
static constexpr uint32_t kStatusLedPortalPeriodMs = 500;
static constexpr uint32_t kStatusLedWifiPeriodMs = 200;
static constexpr uint32_t kStatusLedClockPeriodMs = 1000;
static constexpr uint32_t kStatusLedAuthPeriodMs = 120;

static constexpr uint32_t kNetTaskStackBytes = 12288;
static constexpr uint32_t kUartTaskStackBytes = 4096;
static constexpr int kNetTaskCore = 0;
static constexpr int kUartTaskCore = 1;

// ---------------------------------------------------------------------------
// TLS
// ---------------------------------------------------------------------------
// Verified TLS only: no setInsecure(). The default trust anchors cover the
// Supabase edge (GlobalSign ECC Root CA - R4 through Google Trust Services
// WE1) and Let's Encrypt (ISRG Root X1) for self-hosted deployments. Override
// with SMARTHATCH_ROOT_CA_PEM in a gitignored secrets.h if the deployment uses
// another CA. The PEM may contain more than one certificate.
#ifdef SMARTHATCH_ROOT_CA_PEM
static const char kRootCaPem[] = SMARTHATCH_ROOT_CA_PEM;
#else
static const char kRootCaPem[] = R"pem(
-----BEGIN CERTIFICATE-----
MIIB4TCCAYegAwIBAgIRKjikHJYKBN5CsiilC+g0mAIwCgYIKoZIzj0EAwIwUDEk
MCIGA1UECxMbR2xvYmFsU2lnbiBFQ0MgUm9vdCBDQSAtIFI0MRMwEQYDVQQKEwpH
bG9iYWxTaWduMRMwEQYDVQQDEwpHbG9iYWxTaWduMB4XDTEyMTExMzAwMDAwMFoX
DTM4MDExOTAzMTQwN1owUDEkMCIGA1UECxMbR2xvYmFsU2lnbiBFQ0MgUm9vdCBD
QSAtIFI0MRMwEQYDVQQKEwpHbG9iYWxTaWduMRMwEQYDVQQDEwpHbG9iYWxTaWdu
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEuMZ5049sJQ6fLjkZHAOkrprlOQcJ
FspjsbmG+IpXwVfOQvpzofdlQv8ewQCybnMO/8ch5RikqtlxP6jUuc6MHaNCMEAw
DgYDVR0PAQH/BAQDAgEGMA8GA1UdEwEB/wQFMAMBAf8wHQYDVR0OBBYEFFSwe61F
uOJAf/sKbvu+M8k8o4TVMAoGCCqGSM49BAMCA0gAMEUCIQDckqGgE6bPA7DmxCGX
kPoUVy0D7O48027KqGx2vKLeuwIgJ6iFJzWbVsaj8kfSt24bAgAXqmemFZHe+pTs
ewv4n4Q=
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIIFazCCA1OgAwIBAgIRAIIQz7DSQONZRGPgu2OCiwAwDQYJKoZIhvcNAQELBQAw
TzELMAkGA1UEBhMCVVMxKTAnBgNVBAoTIEludGVybmV0IFNlY3VyaXR5IFJlc2Vh
cmNoIEdyb3VwMRUwEwYDVQQDEwxJU1JHIFJvb3QgWDEwHhcNMTUwNjA0MTEwNDM4
WhcNMzUwNjA0MTEwNDM4WjBPMQswCQYDVQQGEwJVUzEpMCcGA1UEChMgSW50ZXJu
ZXQgU2VjdXJpdHkgUmVzZWFyY2ggR3JvdXAxFTATBgNVBAMTDElTUkcgUm9vdCBY
MTCCAiIwDQYJKoZIhvcNAQEBBQADggIPADCCAgoCggIBAK3oJHP0FDfzm54rVygc
h77ct984kIxuPOZXoHj3dcKi/vVqbvYATyjb3miGbESTtrFj/RQSa78f0uoxmyF+
0TM8ukj13Xnfs7j/EvEhmkvBioZxaUpmZmyPfjxwv60pIgbz5MDmgK7iS4+3mX6U
A5/TR5d8mUgjU+g4rk8Kb4Mu0UlXjIB0ttov0DiNewNwIRt18jA8+o+u3dpjq+sW
T8KOEUt+zwvo/7V3LvSye0rgTBIlDHCNAymg4VMk7BPZ7hm/ELNKjD+Jo2FR3qyH
B5T0Y3HsLuJvW5iB4YlcNHlsdu87kGJ55tukmi8mxdAQ4Q7e2RCOFvu396j3x+UC
B5iPNgiV5+I3lg02dZ77DnKxHZu8A/lJBdiB3QW0KtZB6awBdpUKD9jf1b0SHzUv
KBds0pjBqAlkd25HN7rOrFleaJ1/ctaJxQZBKT5ZPt0m9STJEadao0xAH0ahmbWn
OlFuhjuefXKnEgV4We0+UXgVCwOPjdAvBbI+e0ocS3MFEvzG6uBQE3xDk3SzynTn
jh8BCNAw1FtxNrQHusEwMFxIt4I7mKZ9YIqioymCzLq9gwQbooMDQaHWBfEbwrbw
qHyGO0aoSCqI3Haadr8faqU9GY/rOPNk3sgrDQoo//fb4hVC1CLQJ13hef4Y53CI
rU7m2Ys6xt0nUW7/vGT1M0NPAgMBAAGjQjBAMA4GA1UdDwEB/wQEAwIBBjAPBgNV
HRMBAf8EBTADAQH/MB0GA1UdDgQWBBR5tFnme7bl5AFzgAiIyBpY9umbbjANBgkq
hkiG9w0BAQsFAAOCAgEAVR9YqbyyqFDQDLHYGmkgJykIrGF1XIpu+ILlaS/V9lZL
ubhzEFnTIZd+50xx+7LSYK05qAvqFyFWhfFQDlnrzuBZ6brJFe+GnY+EgPbk6ZGQ
3BebYhtF8GaV0nxvwuo77x/Py9auJ/GpsMiu/X1+mvoiBOv/2X/qkSsisRcOj/KK
NFtY2PwByVS5uCbMiogziUwthDyC3+6WVwW6LLv3xLfHTjuCvjHIInNzktHCgKQ5
ORAzI4JMPJ+GslWYHb4phowim57iaztXOoJwTdwJx4nLCgdNbOhdjsnvzqvHu7Ur
TkXWStAmzOVyyghqpZXjFaH3pO3JLF+l+/+sKAIuvtd7u+Nxe5AW0wdeRlN8NwdC
jNPElpzVmbUq4JUagEiuTDkHzsxHpFKVK7q4+63SM1N95R1NbdWhscdCb+ZAJzVc
oyi3B43njTOQ5yOf+1CceWxG1bQVs5ZufpsMljq4Ui0/1lvh+wjChP4kqKOJ2qxq
4RgqsahDYVvTH9w7jXbyLeiNdd8XM2w9U/t7y0Ff/9yi0GE44Za4rF2LN9d11TPA
mRGunUHBcnWEvgJBQl9nJEiU0Zsnvgc/ubhPgXRR4Xq37Z0j4r7g1SgEEzwxA57d
emyPxgcYxn/eR44/KJ4EBs+lVDR3veyJm+kXQ99b21/+jh5Xos1AnX5iItreGCc=
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
MIICCTCCAY6gAwIBAgINAgPlwGjvYxqccpBQUjAKBggqhkjOPQQDAzBHMQswCQYD
VQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2VzIExMQzEUMBIG
A1UEAxMLR1RTIFJvb3QgUjQwHhcNMTYwNjIyMDAwMDAwWhcNMzYwNjIyMDAwMDAw
WjBHMQswCQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2Vz
IExMQzEUMBIGA1UEAxMLR1RTIFJvb3QgUjQwdjAQBgcqhkjOPQIBBgUrgQQAIgNi
AATzdHOnaItgrkO4NcWBMHtLSZ37wWHO5t5GvWvVYRg1rkDdc/eJkTBa6zzuhXyi
QHY7qca4R9gq55KRanPpsXI5nymfopjTX15YhmUPoYRlBtHci8nHc8iMai/lxKvR
HYqjQjBAMA4GA1UdDwEB/wQEAwIBhjAPBgNVHRMBAf8EBTADAQH/MB0GA1UdDgQW
BBSATNbrdP9JNqPV2Py1PsVq8JQdjDAKBggqhkjOPQQDAwNpADBmAjEA6ED/g94D
9J+uHXqnLrmvT/aDHQ4thQEd0dlq7A/Cr8deVl5c1RxYIigL9zC2L7F8AjEA8GE8
p/SgguMh1YQdc4acLa/KNJvxn7kjNuK8YAOdgLOaVsjh4rsUecrNIdSUtUlD
-----END CERTIFICATE-----
)pem";
#endif
