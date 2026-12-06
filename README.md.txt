# IoT-Based Smart Home Automation and Environmental Monitoring System

An IoT-based Smart Home project using ESP32, DHT22, Firebase Realtime Database and Flutter to monitor environmental conditions and control home devices remotely.

## Project Overview

This project demonstrates a smart home monitoring and automation prototype. The ESP32 collects temperature and humidity readings from a DHT22 sensor and sends the data to Firebase Realtime Database. A Flutter application displays the sensor readings and provides Fan and Light control.

The system is developed and tested using the Wokwi ESP32 simulator.

## Objectives

- Monitor temperature and humidity in real time.
- Send sensor readings to Firebase Realtime Database.
- Control Fan and Light indicators through a Flutter application.
- Display sensor information and historical data.
- Demonstrate IoT communication between ESP32, Firebase and a mobile/web application.

## Technologies Used

| Technology | Purpose |
|---|---|
| ESP32 | Microcontroller |
| DHT22 | Temperature and humidity sensing |
| Wokwi | Hardware simulation |
| Arduino IDE | ESP32 programming |
| Flutter | Application development |
| Dart | Application programming |
| Firebase Authentication | Anonymous authentication |
| Firebase Realtime Database | Cloud data storage |
| GitHub | Project hosting and documentation |

## Hardware Connections

| Component | ESP32 Pin |
|---|---|
| DHT22 VCC | 3V3 |
| DHT22 DATA | GPIO 15 |
| DHT22 GND | GND |
| Fan indicator LED | GPIO 26 |
| Light indicator LED | GPIO 27 |

Use a separate 220Ω resistor in series with each LED. Connect both LED cathodes to GND.

## System Features

### 1. Environmental Monitoring
- Reads temperature using DHT22.
- Reads humidity using DHT22.
- Sends sensor data to Firebase.

### 2. Smart Device Control
- Fan ON/OFF control.
- Light ON/OFF control.
- LED indicators represent the device states in simulation.

### 3. Flutter Application
- Home dashboard.
- Device control screen.
- Analytics screen.
- Activity history.
- Settings screen.

### 4. Firebase Integration
- Anonymous authentication.
- Realtime Database communication.
- Sensor data storage.
- Device command communication.

## Project Screenshots

### Wokwi Circuit
![Wokwi Circuit](Images/wokwi_circuit.png)

### Flutter Home Dashboard
![Home Dashboard](Images/app_home.png)

### Fan and Light Controls
![Device Control](Images/device_control.png)

### Analytics Dashboard
![Analytics](Images/analytics.png)

## Project Architecture

1. DHT22 collects environmental data.
2. ESP32 processes the sensor readings.
3. ESP32 sends the readings to Firebase.
4. Flutter retrieves and displays the readings.
5. Flutter sends Fan and Light commands to Firebase.
6. ESP32 reads the commands and updates the LED indicators.

## Future Improvements

- Connect actual electrical appliances using suitable relay modules and safety protection.
- Add notifications for abnormal temperature and humidity.
- Add energy consumption monitoring.
- Improve security and user access management.
- Develop a dedicated Android application.

## Learning Outcomes

- ESP32 programming.
- Sensor interfacing.
- IoT communication.
- Firebase Realtime Database integration.
- Flutter application development.
- Cloud-connected device control.

## Author

**Arun Mariappan**

B.Tech Electronics and Communication Engineering | Embedded Engineering

Interests: Embedded Systems, IoT, ESP32 and Embedded C.

---

*This project is an educational simulation prototype. The LEDs represent Fan and Light states; they do not directly operate real electrical appliances.*