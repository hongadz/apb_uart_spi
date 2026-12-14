# Sinh src/user_config.json và src/config_merged.json giống tt_tool --create-user-config (sky130A)
import sys, types, os, json
for m in ["git", "git.repo", "klayout", "klayout.db"]:
    if m not in sys.modules:
        try:
            __import__(m)
        except Exception:
            mod = types.ModuleType(m); mod.Repo = object; sys.modules[m] = mod
sys.path.insert(0, os.path.join(sys.argv[1], "tt"))
import yaml
from librelane_utils import librelane_user_config
from config_utils import read_config, write_config, override_config
proj = sys.argv[1]
os.chdir(proj)
info = yaml.safe_load(open("info.yaml"))["project"]
cfg = librelane_user_config("sky130A", info["tiles"], info["top_module"],
                            [f"dir::{s}" for s in info["source_files"]], "dir::../tt/tech/sky130A")
write_config(cfg, "src/user_config", ("json",))
write_config(override_config(read_config("src/config"), read_config("src/user_config")), "src/config_merged")
print(json.dumps(cfg, indent=1))
