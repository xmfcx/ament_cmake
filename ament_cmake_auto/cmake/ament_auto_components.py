# Copyright 2026 Mete Fatih Cırıt
# SPDX-License-Identifier: Apache-2.0

"""Read component declarations for ament_auto_find_build_dependencies()."""

import os
from pathlib import Path
import re
import sys

from catkin_pkg.package import parse_package


def read_components(manifest):
    """Validate active component declarations for direct, public dependencies."""
    package = parse_package(manifest)
    package.evaluate_conditions(os.environ)
    declared = {d.name for d in package.build_depends}
    active = {d.name for d in package.build_depends if d.evaluated_condition}
    public = {d.name for d in package.build_export_depends if d.evaluated_condition}
    seen = set()
    for tag in package.exports:
        if tag.tagname != 'ament_cmake_auto' or not tag.evaluated_condition:
            continue
        attrs = tag.attributes
        unknown = set(attrs) - {
            'dependency', 'cmake_package', 'components', 'targets', 'for_targets', 'condition'}
        if unknown or (tag.content and tag.content.strip()):
            raise ValueError(f'Unexpected attributes or content in {tag}')
        key = attrs.get('dependency', '')
        if key not in declared:
            raise ValueError(f'Expected a declared build dependency in {tag}')
        if key not in active:
            continue
        if key not in public:
            raise ValueError(f"'{key}' needs <depend> or <build_export_depend>")
        if key in seen:
            raise ValueError(f"Duplicate component declaration for '{key}'")
        seen.add(key)

        name = attrs.get('cmake_package', key)
        components = attrs.get('components', '').split()
        targets = attrs.get('targets', '').split()
        consumers = attrs.get('for_targets', '').split()
        # These tokens become arguments in the build and installed CMake files.
        if not components or not all(
            re.fullmatch(r'[A-Za-z0-9_][A-Za-z0-9_.+-]*', word)
            for word in [key, name, *components]
        ):
            raise ValueError(f'Invalid dependency, package or component name in {tag}')
        for attr, values in [('targets', targets), ('for_targets', consumers)]:
            if attr in attrs and (not values or not all(
                re.fullmatch(r'[A-Za-z0-9_][A-Za-z0-9_.:+-]*', word) for word in values
            )):
                raise ValueError(f'Invalid {attr} in {tag}')
        yield key, name, components, targets, consumers


def main():
    """Write project-scoped CMake variables for the auto macros."""
    manifest, output = sys.argv[1:]
    lines = []
    try:
        for key, name, components, targets, consumers in read_components(manifest):
            prefix = f'_${{PROJECT_NAME}}_AUTO_{key}'
            for field, values in [
                ('PACKAGE', [name]), ('COMPONENTS', components),
                ('TARGETS', targets), ('FOR_TARGETS', consumers)
            ]:
                value = ';'.join(values)
                lines.append(f'set({prefix}_{field} "{value}")')
    except ValueError as error:
        sys.exit(f'{manifest}: <ament_cmake_auto>: {error}')
    Path(output).write_text('\n'.join(lines) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
