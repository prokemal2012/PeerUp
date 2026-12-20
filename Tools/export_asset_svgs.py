#!/usr/bin/env python3
"""Convert PNG image sets to self-contained SVGs without altering source pixels."""

import base64
import json
import struct
from pathlib import Path
from xml.etree import ElementTree
from xml.sax.saxutils import escape


PROJECT = Path(__file__).resolve().parents[1]
CATALOG = PROJECT / 'PeerUp' / 'Assets.xcassets'
LINK = '{http://www.w3.org/1999/xlink}href'
PNG_PREFIX = 'data:image/png;base64,'


def png_dimensions(data):
    if data[:8] != b'\x89PNG\r\n\x1a\n' or data[12:16] != b'IHDR':
        raise ValueError('Expected a PNG with an IHDR chunk')
    return struct.unpack('>II', data[16:24])


def make_svg(title, original):
    width, height = png_dimensions(original)
    encoded = base64.b64encode(original).decode('ascii')
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" '
        'xmlns:xlink="http://www.w3.org/1999/xlink" '
        f'width="{width}" height="{height}" viewBox="0 0 {width} {height}">\n'
        f'  <title>{escape(title)}</title>\n'
        f'  <image width="{width}" height="{height}" xlink:href="{PNG_PREFIX}{encoded}"/>\n'
        '</svg>\n'
    )


def verify_svg(svg, original=None):
    root = ElementTree.fromstring(svg)
    image = root.find('{http://www.w3.org/2000/svg}image')
    if image is None or not image.attrib.get(LINK, '').startswith(PNG_PREFIX):
        raise ValueError('Expected an embedded original PNG')
    payload = base64.b64decode(image.attrib[LINK].removeprefix(PNG_PREFIX), validate=True)
    width, height = png_dimensions(payload)
    if root.attrib['viewBox'] != f'0 0 {width} {height}':
        raise ValueError('SVG viewport must match the PNG dimensions')
    if original is not None and original != payload:
        raise ValueError('The embedded PNG differs from its source')


def convert_imageset(imageset):
    contents = imageset / 'Contents.json'
    manifest = json.loads(contents.read_text())
    sources = [image for image in manifest['images'] if image.get('filename')]
    if len(sources) != 1 or sources[0]['idiom'] != 'universal':
        raise ValueError(f'Expected one universal source in {imageset.name}')
    path = imageset / sources[0]['filename']
    if path.suffix.lower() == '.png':
        original = path.read_bytes()
        svg = make_svg(imageset.stem, original)
        verify_svg(svg, original)
    elif path.suffix.lower() == '.svg':
        svg = path.read_text()
        verify_svg(svg)
    else:
        raise ValueError(f'Unsupported source format: {path.name}')

    # Data sets store the source once. An SVG image set causes actool to make
    # upscaled copies, and their dimensions would invalidate atlas crop bounds.
    dataset = imageset.with_suffix('.dataset')
    dataset.mkdir()
    filename = path.with_suffix('.svg').name
    (dataset / filename).write_text(svg)
    manifest = {
        'data': [{'filename': filename, 'idiom': 'universal', 'universal-type-identifier': 'public.svg-image'}],
        'info': {'author': 'xcode', 'version': 1},
    }
    (dataset / 'Contents.json').write_text(json.dumps(manifest, indent=2) + '\n')
    path.unlink()
    contents.unlink()
    (imageset / '.DS_Store').unlink(missing_ok=True)
    imageset.rmdir()


def main():
    imagesets = sorted(CATALOG.glob('*.imageset'))
    for imageset in imagesets:
        convert_imageset(imageset)

    # Keep the supplied opaque PNG as the iOS app icon. Export its SVG source
    # alongside the original artwork without adding a second bundled icon.
    icon = (CATALOG / 'AppIcon.appiconset' / 'AppIcon.png').read_bytes()
    icon_svg = PROJECT / 'Art' / 'AppIcon.svg'
    svg = make_svg('PeerUp App Icon', icon)
    verify_svg(svg, icon)
    icon_svg.write_text(svg)
    artwork = sorted(CATALOG.glob('*.dataset/*.svg'))
    for path in artwork:
        verify_svg(path.read_text())
    print(f'Validated {len(artwork)} SVG assets and exported the AppIcon SVG.')


if __name__ == '__main__':
    main()
