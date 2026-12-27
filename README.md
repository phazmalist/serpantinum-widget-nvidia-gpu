# GPU widget

A standalone Serpantinum desktop widget with **Default**, **Circle**, and
**Graph** faces matching the built-in CPU widget. It displays utilization,
temperature, and VRAM for the first NVIDIA GPU by querying:

```sh
nvidia-smi --id=0 --query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total --format=csv,noheader,nounits
```

The widget uses the documented `plugin.exec(argv, callback)` plugin API and
requests the **Run commands** (`exec`) permission. It queries only while visible,
does not add a system service, and does not patch Serpantinum files. Each query
acts as a runtime check for `nvidia-smi`; if the executable or a working NVIDIA
driver is unavailable, the widget reports that the query failed and logs the
error.

## Install

Link this folder while developing:

```sh
serpantinum plugin link ./plugins/nvidia-gpu
```

Once this plugin has been submitted to and accepted by the marketplace, install
it there with `serpantinum plugin search gpu` and
`serpantinum plugin install phazmalist.nvidia-gpu`.

To install directly from GitHub before marketplace approval, use
`serpantinum plugin install phazmalist/scripts` in a terminal. An unchecked
repository install requires typing `yes` twice; inspect the repository and the
commit shown by Serpantinum before confirming.

Validate the folder with `serpantinum plugin validate ./plugins/nvidia-gpu`.
