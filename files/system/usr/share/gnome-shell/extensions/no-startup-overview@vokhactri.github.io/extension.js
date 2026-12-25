import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as OverviewControls from 'resource:///org/gnome/shell/ui/overviewControls.js';
import { Extension } from 'resource:///org/gnome/shell/extensions/extension.js';

/**
 * Keep Overview from showing at login
 *
 * Loads first among all extensions (session-modes length 3, ahead of
 * blur-my-shell's 2 and single-mode extensions' 1) so it can intercept
 * Main.overview.runStartupAnimation before GNOME Shell's async startup
 * animation shows Overview. If the animation already started or just
 * finished, it immediately hides Overview instead.
 */
export default class NoStartupOverview extends Extension {
    enable() {
        if (Main.sessionMode.currentMode !== 'user')
            return;

        if (Main.layoutManager._startingUp) {
            this._originalRunStartupAnimation = Main.overview.runStartupAnimation;
            Main.overview.runStartupAnimation = async () => {
                const stateAdjustment = Main.overview._overview?.controls?._stateAdjustment;
                if (stateAdjustment)
                    stateAdjustment.value = OverviewControls.ControlsState.HIDDEN;
            };

            if (Main.overview.visible)
                this._hideOverviewSilently();

            this._startupCompleteId = Main.layoutManager.connect(
                // @ts-expect-error -- @girs/gnome-shell does not type LayoutManager signals in connect()
                'startup-complete',
                () => this._restore(false),
            );
            return;
        }

        // Fallback when startup-complete finished before extensions loaded:
        // _activationTime stays 0 for runStartupAnimation() and becomes > 0
        // on any user-initiated Overview open.
        if (Main.overview.visible && !Main.overview._activationTime) {
            this._hideOverviewSilently();
            this._restoreOpacityOnHidden();
        }
    }

    disable() {
        this._restore(true);
    }

    /**
     * Hide Overview while its group is transparent, so nothing flashes
     */
    _hideOverviewSilently() {
        this._hidOverviewGroup = true;
        Main.layoutManager.overviewGroup.opacity = 0;
        const stateAdjustment = Main.overview._overview?.controls?._stateAdjustment;
        if (stateAdjustment)
            stateAdjustment.value = OverviewControls.ControlsState.HIDDEN;
        Main.overview.hide();
    }

    /**
     * Make the Overview group opaque again once Overview is hidden
     */
    _restoreOpacityOnHidden() {
        if (!this._hidOverviewGroup)
            return;

        if (Main.overview.visible) {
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

    /**
     * Disconnect signals and undo the changes made to Overview
     *
     * @param {boolean} forDisable - true to restore the opacity immediately,
     *   false to wait until Overview is hidden
     */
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
            if (!forDisable) {
                this._restoreOpacityOnHidden();
            } else {
                Main.layoutManager.overviewGroup.opacity = 255;
                this._hidOverviewGroup = false;
            }
        }
    }
}
