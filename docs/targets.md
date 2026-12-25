# Target devices

"Published" values have not been checked on the real device. "Device notes" come
from the owner's earlier tests on their own HY320, dated 2026-12-24.

| | R36S | HY320 |
| --- | --- | --- |
| SoC | Rockchip RK3326 (published) | Allwinner H713 (device notes) |
| CPU | Cortex-A35, 64-bit (published) | 4x Cortex-A53, 64-bit (device notes) |
| GPU | Mali-G31 MP2 (published) | Mali-G31 with Panfrost (device notes) |
| RAM | 1 GB (published) | 1 GB (device notes) |
| Display | 640x480 (published) | 1280x720 (device notes) |
| System | Linux, exact firmware unknown | Arch Linux ARM, which replaced the stock Android (device notes) |

## To confirm on the devices

- R36S: firmware name and version, board revision (clones are common), glibc
  version, OpenGL ES version and driver.
- HY320: glibc version, OpenGL ES version reported to applications, audio.

## Sources

- R36S: <https://www.handhelds.wiki/R36S>
- HY320: the owner's device notes. They differ from some published H713 sources,
  which describe other boards or name a Mali-T720.
