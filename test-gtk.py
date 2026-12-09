#!/usr/bin/env python3
"""Exerce les cinq modules sur GTK/Cinnamon, dans un Xvfb privé."""
import importlib
import os
import pathlib
import sys
import time
from unittest.mock import patch

repo = pathlib.Path('/2tb/anasoft/LesBin/0.15/repo')
root = repo/'overlay/usr/share'
sys.path[:0] = [str(root/'lesbin/control'), str(root/'cinnamon/cinnamon-settings/modules'),
               '/usr/share/cinnamon/cinnamon-settings', '/usr/share/cinnamon/cinnamon-settings/bin']
import gi
gi.require_version('Gtk','3.0')
from gi.repository import GLib, Gtk
import view

context = GLib.MainContext.default()
for name in ('savepoints','kernel','limine','driver','gaming'):
    module = importlib.import_module(f'cs_lesbin_{name}')
    window = Gtk.Window()
    content = Gtk.Box()
    window.add(content)
    instance = module.Module(content)
    assert instance.category == 'admin' and instance.name == f'lesbin_{name}'
    with patch.object(view.Page,'refresh',lambda self: None):
        instance.on_module_selected()
    content.add(instance.page)
    window.show_all()
    while context.pending():
        context.iteration(False)
    assert instance.controls.get_children()
    assert instance.sidePage is not None
    with patch.object(view.Gtk.MessageDialog,'run',return_value=Gtk.ResponseType.CANCEL),          patch.object(view.Page,'run') as executor:
        instance.privileged('remove','objet-de-test')
        executor.assert_not_called()
    if name == 'kernel':
        assert hasattr(instance, 'selector')
        instance.update_choices({'noyaux': [{'nom':'linux6.18'}]})
        assert instance.selector.get_active_id() == 'linux6.18'
    if name == 'gaming':
        bundle = pathlib.Path('/etc/skel/Desktop/minihud-0.5-x86_64.AppImage')
        with (
            patch.object(view.GLib, 'find_program_in_path', return_value=None),
            patch.object(view.Path, 'home', return_value=pathlib.Path('/nonexistent')),
            patch.object(view.Path, 'is_file', return_value=True),
            patch.object(view.os, 'access', side_effect=lambda path, _: path == bundle),
            patch.object(view.subprocess, 'Popen') as launch,
        ):
            instance.minihud()
            assert launch.call_args.args[0] == [str(bundle), '--settings']
            assert launch.call_args.kwargs['env']['APPIMAGE_EXTRACT_AND_RUN'] == '1'
        with patch.object(view.GLib, 'find_program_in_path', return_value='/usr/bin/minihud-settings'), patch.object(view.subprocess, 'Popen') as launch:
            instance.minihud()
            launch.assert_called_once_with(['/usr/bin/minihud-settings'], env=None)
        print('PASS lancement miniHud AppImage et priorité du configurateur installé', flush=True)
    window.destroy()
    print(f'PASS {name} GTK3/Cinnamon et annulation', flush=True)
