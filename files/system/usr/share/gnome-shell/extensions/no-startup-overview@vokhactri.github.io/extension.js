import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as OverviewControls from 'resource:///org/gnome/shell/ui/overviewControls.js';
import { Extension } from 'resource:///org/gnome/shell/extensions/extension.js';

// Loads ahead of single-mode extensions (session-modes length 2) so it can
// intercept Main.overview.runStartupAnimation before GNOME Shell's async
// startup animation shows Overview, and hides overviewGroup immediately if
// the startup animation already began.
export default class NoStartupOverview extends Extension {
    enable() {
        if (!Main.layoutManager._startingUp)
            return;

        this._originalRunStartupAnimation = Main.overview.runStartupAnimation;
        Main.overview.runStartupAnimation = async () => {
            const stateAdjustment = Main.overview._overview?.controls?._stateAdjustment;
            if (stateAdjustment)
                stateAdjustment.value = OverviewControls.ControlsState.HIDDEN;
        };

        if (Main.overview.visible) {
            this._hidOverviewGroup = true;
            Main.layoutManager.overviewGroup.opacity = 0;
            const stateAdjustment = Main.overview._overview?.controls?._stateAdjustment;
            if (stateAdjustment)
                stateAdjustment.value = OverviewControls.ControlsState.HIDDEN;
            Main.overview.hide();
        }

        this._startupCompleteId = Main.layoutManager.connect(
            'startup-complete',
            () => this._restore(false),
        );
    }

    disable() {
        this._restore(true);
    }

    _restore(forDisable) {
        if (this._startupCompleteId) {
            Main.layoutManager.disconnect(this._startupCompleteId);
            this._startupCompleteId = 0;
        }
        if (this._hiddenId) {
            Main.overview.disconnect(this._hiddenId);
            this._hiddenId = 0;
        }
        if (this._originalRunStartupAnimation) {
            Main.overview.runStartupAnimation = this._originalRunStartupAnimation;
            this._originalRunStartupAnimation = null;
        }
        if (this._hidOverviewGroup) {
            if (Main.overview.visible && !forDisable) {
                this._hiddenId = Main.overview.connect('hidden', () => {
                    Main.overview.disconnect(this._hiddenId);
                    this._hiddenId = 0;
                    Main.layoutManager.overviewGroup.opacity = 255;
                    this._hidOverviewGroup = false;
                });
            } else {
                Main.layoutManager.overviewGroup.opacity = 255;
                this._hidOverviewGroup = false;
            }
        }
    }
}
