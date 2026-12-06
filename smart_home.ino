
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <ArduinoJson.h>
#include <DHT.h>
#include <Preferences.h>

// =====================================
// 1. WIFI CONFIGURATION
// =====================================

const char* WIFI_SSID = "Wokwi-GUEST";
const char* WIFI_PASSWORD = "";

// =====================================
// 2. FIREBASE CONFIGURATION
// =====================================

// Replace with your Firebase Web API Key
const char* FIREBASE_API_KEY =
    "AIzaSyANrKXUiGRynxx3XTtK-Qm95Z5upWtfFV0";

const char* DATABASE_URL =
    "https://safe-sight-456c9-default-rtdb.firebaseio.com";

// =====================================
// 3. HARDWARE CONFIGURATION
// =====================================

#define DHT_PIN 15
#define DHT_TYPE DHT22

#define FAN_LED 26
#define LIGHT_LED 27

DHT dht(DHT_PIN, DHT_TYPE);

// =====================================
// 4. FIREBASE AUTH VARIABLES
// =====================================

Preferences preferences;

String idToken = "";
String refreshToken = "";
String esp32Uid = "";

unsigned long tokenExpiryTime = 0;

// =====================================
// 5. TIMERS
// =====================================

unsigned long lastSensorUpload = 0;
unsigned long lastCommandCheck = 0;

const unsigned long SENSOR_INTERVAL = 5000;
const unsigned long COMMAND_INTERVAL = 2000;

// =====================================
// 6. WIFI CONNECTION
// =====================================

void connectWiFi() {

  if (WiFi.status() == WL_CONNECTED) {
    return;
  }

  Serial.println("Connecting to Wi-Fi...");

  WiFi.mode(WIFI_STA);

  // Channel 6 is important for Wokwi
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD, 6);

  int attempts = 0;

  while (WiFi.status() != WL_CONNECTED && attempts < 60) {
    Serial.print(".");
    delay(500);
    attempts++;
  }

  Serial.println();

  if (WiFi.status() == WL_CONNECTED) {

    Serial.println("Wi-Fi connected!");

    Serial.print("IP address: ");
    Serial.println(WiFi.localIP());

  } else {

    Serial.println("Wi-Fi connection failed!");
    Serial.println("Will retry in the main loop.");

  }
}

// =====================================
// 7. FIREBASE ANONYMOUS SIGN-IN
// =====================================

bool anonymousSignIn() {

  Serial.println("Firebase anonymous sign-in...");

  WiFiClientSecure client;
  client.setInsecure();

  HTTPClient http;

  String url =
      "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=" +
      String(FIREBASE_API_KEY);

  if (!http.begin(client, url)) {
    Serial.println("Authentication connection failed.");
    return false;
  }

  http.setTimeout(15000);
  http.addHeader("Content-Type", "application/json");

  String payload = "{\"returnSecureToken\":true}";

  int code = http.POST(payload);
  String response = http.getString();

  http.end();

  if (code != 200) {

    Serial.print("Sign-in error: ");
    Serial.println(code);
    Serial.println(response);

    return false;
  }

  JsonDocument doc;

  DeserializationError error =
      deserializeJson(doc, response);

  if (error) {
    Serial.println("Authentication JSON error.");
    return false;
  }

  idToken = doc["idToken"].as<String>();
  refreshToken = doc["refreshToken"].as<String>();
  esp32Uid = doc["localId"].as<String>();

  unsigned long expiresIn =
      doc["expiresIn"].as<unsigned long>();

  tokenExpiryTime =
      millis() + (expiresIn - 300) * 1000UL;

  preferences.begin("firebase", false);

  preferences.putString("refreshToken", refreshToken);

  preferences.end();

  Serial.println("Firebase anonymous sign-in successful!");

  Serial.print("ESP32 Firebase UID: ");
  Serial.println(esp32Uid);

  return idToken.length() > 0 &&
         refreshToken.length() > 0 &&
         esp32Uid.length() > 0;
}

// =====================================
// 8. REFRESH FIREBASE TOKEN
// =====================================

bool refreshFirebaseToken() {

  if (refreshToken.length() == 0) {
    return false;
  }

  Serial.println("Refreshing Firebase token...");

  WiFiClientSecure client;
  client.setInsecure();

  HTTPClient http;

  String url =
      "https://securetoken.googleapis.com/v1/token?key=" +
      String(FIREBASE_API_KEY);

  if (!http.begin(client, url)) {
    return false;
  }

  http.setTimeout(15000);

  http.addHeader(
      "Content-Type",
      "application/x-www-form-urlencoded"
  );

  String payload =
      "grant_type=refresh_token&refresh_token=" + refreshToken;

  int code = http.POST(payload);

  String response = http.getString();

  http.end();

  if (code != 200) {

    Serial.print("Token refresh error: ");
    Serial.println(code);

    Serial.println(response);

    return false;
  }

  JsonDocument doc;

  DeserializationError error =
      deserializeJson(doc, response);

  if (error) {
    Serial.println("Token refresh JSON error.");
    return false;
  }

  idToken = doc["id_token"].as<String>();

  refreshToken = doc["refresh_token"].as<String>();

  esp32Uid = doc["user_id"].as<String>();

  unsigned long expiresIn =
      doc["expires_in"].as<unsigned long>();

  tokenExpiryTime =
      millis() + (expiresIn - 300) * 1000UL;

  preferences.begin("firebase", false);

  preferences.putString("refreshToken", refreshToken);

  preferences.end();

  Serial.println("Firebase token refreshed!");

  return idToken.length() > 0;
}

// =====================================
// 9. CHECK FIREBASE AUTHENTICATION
// =====================================

bool ensureFirebaseAuth() {

  if (WiFi.status() != WL_CONNECTED) {
    return false;
  }

  if (idToken.length() > 0 &&
      (long)(millis() - tokenExpiryTime) < 0) {

    return true;
  }

  if (refreshToken.length() > 0) {

    if (refreshFirebaseToken()) {
      return true;
    }

    Serial.println("Refresh failed. Signing in again.");

    refreshToken = "";
  }

  return anonymousSignIn();
}

// =====================================
// 10. FIREBASE DATABASE REQUEST
// =====================================

bool firebaseRequest(
    const String& path,
    const String& method,
    const String& payload,
    String& response) {

  if (!ensureFirebaseAuth()) {

    Serial.println("Firebase authentication unavailable.");

    return false;
  }

  WiFiClientSecure client;
  client.setInsecure();

  HTTPClient http;

  String url =
      String(DATABASE_URL) + "/" + path +
      ".json?auth=" + idToken;

  if (!http.begin(client, url)) {

    Serial.println("Firebase HTTP initialization failed.");

    return false;
  }

  http.setTimeout(15000);

  http.addHeader("Content-Type", "application/json");

  int code = -1;

  if (method == "PUT") {

    code = http.PUT(payload);

  } else if (method == "GET") {

    code = http.GET();

  }

  if (code > 0) {

    response = http.getString();

    Serial.print("Firebase HTTP code: ");
    Serial.println(code);

  } else {

    Serial.print("HTTP error: ");
    Serial.println(http.errorToString(code));

  }

  http.end();

  if (code == 401 || code == 403) {

    Serial.println("Firebase authentication/permission error.");

    idToken = "";
  }

  return code >= 200 && code < 300;
}

// =====================================
// 11. UPLOAD SENSOR DATA
// =====================================

void uploadSensorData() {

  float temperature = dht.readTemperature();

  float humidity = dht.readHumidity();

  if (isnan(temperature) || isnan(humidity)) {

    Serial.println("DHT22 reading failed!");

    return;
  }

  Serial.println();
  Serial.println("Sensor readings:");

  Serial.print("Temperature: ");
  Serial.println(temperature);

  Serial.print("Humidity: ");
  Serial.println(humidity);

  JsonDocument doc;

  doc["temperature"] = temperature;

  doc["humidity"] = humidity;

  doc["timestamp"][".sv"] = "timestamp";

  String payload;

  serializeJson(doc, payload);

  String path =
      "esp32/" + esp32Uid + "/sensors";

  String response;

  if (firebaseRequest(path, "PUT", payload, response)) {

    Serial.println("Sensor data uploaded successfully!");

  } else {

    Serial.println("Sensor upload failed!");

    Serial.println(response);

  }
}

// =====================================
// 12. READ FAN AND LIGHT COMMANDS
// =====================================

void checkDeviceCommands() {

  String response;

  if (!firebaseRequest(
          "deviceCommands",
          "GET",
          "",
          response
      )) {

    Serial.println("Could not read device commands.");

    return;
  }

  JsonDocument doc;

  DeserializationError error =
      deserializeJson(doc, response);

  if (error) {

    Serial.println("Command JSON parsing failed.");

    return;
  }

  bool fan = doc["fan"] | false;

  bool light = doc["light"] | false;

  digitalWrite(FAN_LED, fan ? HIGH : LOW);

  digitalWrite(LIGHT_LED, light ? HIGH : LOW);

  Serial.print("Fan: ");

  Serial.println(fan ? "ON" : "OFF");

  Serial.print("Light: ");

  Serial.println(light ? "ON" : "OFF");
}

// =====================================
// 13. SETUP
// =====================================

void setup() {

  Serial.begin(115200);

  pinMode(FAN_LED, OUTPUT);

  pinMode(LIGHT_LED, OUTPUT);

  digitalWrite(FAN_LED, LOW);

  digitalWrite(LIGHT_LED, LOW);

  dht.begin();

  Serial.println();

  Serial.println("================================");

  Serial.println("SMART HOME IOT SYSTEM");

  Serial.println("ESP32 INITIALIZATION");

  Serial.println("================================");

  connectWiFi();

  if (WiFi.status() == WL_CONNECTED) {

    preferences.begin("firebase", true);

    refreshToken =
        preferences.getString("refreshToken", "");

    preferences.end();

    if (!ensureFirebaseAuth()) {

      Serial.println("Initial Firebase authentication failed.");

    }
  }
}

// =====================================
// 14. MAIN LOOP
// =====================================

void loop() {

  if (WiFi.status() != WL_CONNECTED) {

    connectWiFi();

  }

  if (WiFi.status() == WL_CONNECTED) {

    unsigned long currentTime = millis();

    if (currentTime - lastSensorUpload >= SENSOR_INTERVAL) {

      lastSensorUpload = currentTime;

      uploadSensorData();

    }

    if (currentTime - lastCommandCheck >= COMMAND_INTERVAL) {

      lastCommandCheck = currentTime;

      checkDeviceCommands();

    }
  }

  delay(100);
}
