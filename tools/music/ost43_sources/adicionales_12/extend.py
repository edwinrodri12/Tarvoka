import json
from pathlib import Path
from catalog import TRACKS
TRACKS.extend(json.loads((Path(__file__).parent/"extended_catalog.json").read_text()))
