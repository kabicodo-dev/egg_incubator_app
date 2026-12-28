# Bluetooth Real-Time Monitoring Summary

- **Bluetooth supports real-time monitoring within its communication range.** “Real-time” refers to how promptly readings update—not the distance between the incubator and the phone.
- **Bluetooth alone does not provide internet-based monitoring.** This requires an internet-connected phone or gateway to forward readings to a cloud server, or Wi-Fi/cellular hardware at the incubator.
- **Bluetooth can still be used for local monitoring.** The paper should not claim cloud-based or anywhere-access monitoring unless those features are implemented.
- **Test both timing and range.** Measure the update interval, delivery delay, and reliable reception at different distances, including with obstacles. The app should clearly indicate when the connection is lost or readings become outdated.
- **Report the maximum reliable tested distance under the test conditions.** Range depends on the Bluetooth module, phone, antenna, obstacles, and interference; it is not a universal limit of the application.

## Suggested Project Description

> The application provides real-time temperature and humidity monitoring within the tested Bluetooth communication range.

Support the term “real-time” with measured update intervals and delivery delays. Range testing alone does not establish real-time performance.
