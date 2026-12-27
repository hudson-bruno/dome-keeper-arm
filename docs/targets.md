# Target devices

"Published" values have not been checked on the real device. "Device notes" come
from the owner's earlier tests on their own HY320, dated 2026-12-24.

| | R36S | HY320 |
| --- | --- | --- |
| SoC | Rockchip RK3326 (published) | Allwinner H713 (device notes) |
| CPU | Cortex-A35, 64-bit (published) | 4x Cortex-A53, 64-bit (device notes) |
| GPU | Mali-G31, OpenGL ES 3.2 with ARM's driver r13p0 (measured); the driver reports 1 core (measured), published as MP2 | Mali-G31 with Panfrost (device notes) |
| RAM | 1 GB (published), 897 MB usable (measured) | 1 GB (device notes) |
| Display | 640x480 (published) | 1280x720 (device notes) |
| System | ArkOS 2.0 (07312025), kernel 4.4.189, glibc 2.30 (measured) | Arch Linux ARM, which replaced the stock Android (device notes) |

## To confirm on the devices

- R36S: board revision (clones are common).
- HY320: glibc version, OpenGL ES version reported to applications, audio.

## Speed on the R36S

Measured on the owner's R36S on 2026-12-26 at 640x480: two processor cores, medium
map, console at about 80 C, processor clock left as ArkOS sets it, average of two
runs.

| Scene | Time per frame | Frames per second |
| --- | --- | --- |
| Dome | 18.0 ms | 56 |
| Mine | 22.0 ms | 46 |
| Digging (one run) | 28.4 ms | 35 |
| Wave with 3 monsters | 23.1 ms | 43 |
| Late wave with 17 monsters | 29.7 ms | 34 |

In fog a frame takes 23.4 ms, with the game's own way to draw it 27.1 ms (two runs,
switched back and forth within each).

The graphics driver has to prepare a shader for each kind of effect, 0.6 to 1.9 seconds
each on the R36S, once for each console. `tools/stubs/PortEffects.gd` does this for all
of them at the first start (165 effects in 167 seconds, measured from an empty store; at
least 139 MB of memory stayed free) and the port keeps the results in its `shader_cache`.
They are made again when the driver or our changes to shaders change; after an update
only new ones are made. Menus also had to wait for program code to come back from the
card; `tools/memtrim/keepcode.c` keeps it in memory during a level. The save at
the start and end of each wave is written on another core (`tools/stubs/PortSave.gd`): the
longest frame there went from 181-217 ms to 52-71 ms (three waves each way in one run,
with the save in memory instead of on the card).

Compare builds only at the same temperature: above about 80 C the console lowers
its own clock.

## Sources

- R36S: <https://www.handhelds.wiki/R36S>
- HY320: the owner's device notes. They differ from some published H713 sources,
  which describe other boards or name a Mali-T720.
