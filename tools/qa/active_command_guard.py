"""Fail-closed command-screen calibration, not visual certification.

Templates are the exact native 3D captures bound by the admitted build.
The conservative thresholds below are provisional until real emulator data.
"""
import io
from pathlib import Path, PurePosixPath
import zipfile
from PIL import Image, ImageChops, ImageStat
import admit_3d_api36_runtime as admission

TAGS = ('active_command', 'active_battle_first', 'active_resumed', 'active_home')
CONTROLS = ('save', 'resume')
MARGIN = .035
LIMITS = {'screen': .07, 'save': .10, 'resume': .10}


def load_templates(archive, admitted, native_proof):
    archive = Path(archive)
    upstream = admitted['native_upstream']
    admission.need(archive.stat().st_size == upstream['size'] and
                   'sha256:' + admission.file_sha(archive) == upstream['digest'], 'Native template archive mismatch')
    admission.need(native_proof['status'] == 'PASS_3D_BACK_NATIVE_ARCHIVE_CONTENT_ONLY' and
                   native_proof['harness_commit'] == upstream['head_sha'] and
                   native_proof['source_commit'] == admitted['source_commit'] and
                   native_proof['source_tree'] == admitted['source_tree'], 'Wrong native proof')
    hashes = native_proof['desktop_calibration_sha256']
    result = {}
    with zipfile.ZipFile(archive) as z:
        names = admission.inventory(z, admission.LIMIT)
        for tag in TAGS:
            found = [n for n in names if PurePosixPath(n).name == tag + '.png']
            admission.need(len(found) == 1, 'Wrong template roster: ' + tag)
            raw = z.read(found[0])
            admission.need(admission.sha(raw) == hashes[tag], 'Template digest mismatch: ' + tag)
            with Image.open(io.BytesIO(raw)) as im:
                admission.need(im.format == 'PNG' and im.size == (1520, 720), 'Wrong template dimensions: ' + tag)
                result[tag] = im.convert('RGB').resize((2280, 1080), Image.Resampling.BILINEAR)
    return result


def difference(a, b):
    return sum(ImageStat.Stat(ImageChops.difference(a, b)).mean) / (3 * 255)


class CommandGuard:
    def __init__(self, templates, ref):
        admission.need(set(templates) == set(TAGS), 'Wrong command template inventory')
        self.regions = {'screen': ((0, 0, 2280, 1006), (228, 101))}
        for name in CONTROLS:
            x, y = [round(v * extent) for v, extent in zip(ref['points'][name], (2280, 1080))]
            box = (x - 48, y - 24, x + 48, y + 24)
            admission.need(8 <= box[0] < box[2] <= 2272 and 8 <= box[1] < box[3] <= 1006,
                           'Command control patch outside safe area: ' + name)
            self.regions[name] = (box, (48, 24))
        a, b = [self.regions[n][0] for n in CONTROLS]
        admission.need(a[2] <= b[0] or b[2] <= a[0] or a[3] <= b[1] or b[3] <= a[1], 'Overlapping command patches')
        self.samples = {name: self.features(im) for name, im in templates.items()}
        expected = self.samples['active_command']
        for region, feature in expected.items():
            admission.need(max(ImageStat.Stat(feature).stddev) >= 4, 'Uninformative command template: ' + region)
            for tag in TAGS[1:]:
                admission.need(difference(feature, self.samples[tag][region]) >= MARGIN,
                               'Ambiguous command template: ' + region + ' / ' + tag)

    def features(self, image):
        admission.need(image.size == (2280, 1080), 'Wrong physical frame size')
        return {name: image.convert('RGB').crop(box).resize(size, Image.Resampling.BOX)
                for name, (box, size) in self.regions.items()}

    def verify(self, frame):
        with Image.open(frame) as im:
            admission.need(im.format == 'PNG', 'Expected PNG screenshot')
            actual = self.features(im)
        results = {}
        for name, feature in actual.items():
            target = difference(feature, self.samples['active_command'][name])
            alternative = min(difference(feature, self.samples[tag][name]) for tag in TAGS[1:])
            admission.need(target <= LIMITS[name] and alternative - target >= MARGIN,
                           'Command calibration rejected: ' + name)
            results[name] = {'distance': round(target, 6), 'alternative_distance': round(alternative, 6)}
        return {'status': 'COMMAND_TEMPLATE_MATCH_CALIBRATION_ONLY', 'regions': results,
                'visual_approved': False, 'production_approved': False}
