# Target devices

Published values have not been checked on the real devices yet. Replace them
with measured values when that happens.

| | R36S | HY320 |
| --- | --- | --- |
| SoC | Rockchip RK3326 (published) | Allwinner H713 (reported by the owner) |
| CPU | Cortex-A35, 64-bit (published) | Cortex-A53, 64-bit (published for the H713) |
| GPU | Mali-G31 MP2 (published) | Mali-T720 (published for the H713, untested) |
| RAM | 1 GB (published) | Unknown |
| Display | 640x480 (published) | Full HD (published) |
| System | Linux, exact firmware unknown | Android 11 (published) |

## To confirm on the devices

- R36S: firmware name and version, board revision (clones are common), glibc
  version, OpenGL ES version and driver.
- HY320: RAM, Android version, 32-bit or 64-bit userspace, OpenGL ES version.

## Sources

- R36S: <https://www.handhelds.wiki/R36S>
- HY320: <https://www.notebookcheck.net/Magcubic-HY320-Cheap-and-compact-projector-with-WiFi-and-Full-HD.846156.0.html>
- H713: <https://github.com/shift/sun50iw12p1-research>
