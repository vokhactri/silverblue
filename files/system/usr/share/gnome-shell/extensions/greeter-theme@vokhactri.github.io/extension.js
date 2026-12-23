import { Extension } from 'resource:///org/gnome/shell/extensions/extension.js';

// All the work is in gdm.css, which GNOME Shell loads and unloads by itself.
export default class GreeterTheme extends Extension {
    enable() {}

    disable() {}
}
