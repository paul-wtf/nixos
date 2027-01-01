{ lib, palette }:
let
  inherit (palette) hex;
  alpha = color: aa: "${hex.${color}}${aa}";

  each = names: color: lib.genAttrs names (_: color);

  # Sunbird expands these into a family of Discord tokens each.
  aliases = {
    bg-tertiary = hex.bg;
    bg-secondary = hex.bg;
    bg-primary = hex.bg;
    bg-elevated = hex.panel;
    accent-color = hex.accent;
    text-normal = hex.fg;
    text-muted = hex.dim;
    ui-border-color = hex.surface;
  };

  surfaces = {
    background-base-low = hex.panel;
    background-surface-high = hex.panel;
    background-surface-higher = hex.surface;
    background-surface-highest = hex.line;
    background-secondary-alt = hex.panel;
    bg-surface-raised = hex.panel;
    card-background-default = hex.panel;
    card-secondary-background-default = hex.panel;
    card-border-default = hex.line;
    modal-background = hex.panel;
    modal-footer-background = hex.panel;
    chat-background-default = hex.bg;
    channeltextarea-background = hex.panel;
    user-profile-container-background = hex.panel;
    user-profile-overlay-background = hex.panel;
    user-profile-overlay-background-hover = hex.surface;
    user-profile-border = hex.line;
    guild-folder-background = hex.panel;
    voice-video-video-tile-background = hex.panel;
    embed-background-alternate = hex.surface;
    custom-status-bubble-bg = hex.surface;
  };

  borders = {
    border-muted = hex.surface;
    border-normal = hex.line;
    border-strong = hex.base0F;
    border-focus = hex.accent;
    input-border-default = hex.line;
    input-border-hover = hex.base0F;
    input-border-active = hex.accent;
    input-border-error-default = hex.alert;
  };

  text = {
    text-strong = hex.fg;
    text-subtle = hex.dim;
    text-invert = hex.onAccent;
    header-primary = hex.fg;
    icon-strong = hex.fg;
    icon-subtle = hex.dim;
    input-text-default = hex.fg;
    input-background-default = hex.panel;
    text-link = hex.ok;
    icon-link = hex.ok;
    channel-icon = hex.dim;
    interactive-text-default = hex.dim;
    interactive-text-hover = hex.fg;
    interactive-text-active = hex.fg;
    interactive-icon-default = hex.dim;
    interactive-icon-hover = hex.fg;
    interactive-icon-active = hex.fg;
    redesign-channel-name-text = hex.fg;
    tab-label-text-focused = hex.fg;
  };

  states = {
    background-mod-muted = alpha "fg" "0a";
    background-mod-subtle = alpha "fg" "14";
    background-mod-normal = alpha "fg" "1f";
    background-mod-strong = alpha "fg" "33";
    interactive-background-hover = alpha "fg" "14";
    interactive-background-active = alpha "fg" "2b";
    interactive-background-selected = alpha "fg" "22";
    message-background-hover = alpha "fg" "0a";
    message-mentioned-background-default = alpha "alert" "1f";
    message-mentioned-background-hover = alpha "alert" "2b";
    message-highlight-background-default = alpha "warn" "1a";
    message-highlight-background-hover = alpha "warn" "26";
    keyword-highlight-background = alpha "alert" "40";
    mention-foreground = hex.fg;
    mention-background = alpha "fg" "26";
    spoiler-hidden-background = hex.line;
    spoiler-hidden-background-hover = hex.base0F;
    spoiler-revealed-background = hex.surface;
    scrollbar-auto-thumb = hex.base0F;
    scrollbar-auto-track = "#00000000";
    scrollbar-thin-thumb = hex.base0F;
    scrollbar-thin-track = "#00000000";
  };

  controls =
    each [
      "control-secondary-text-default"
      "control-secondary-text-hover"
      "control-secondary-text-active"
      "control-secondary-icon-default"
      "control-secondary-icon-hover"
      "control-secondary-icon-active"
      "control-icon-only-icon-hover"
      "control-icon-only-icon-active"
      "button-outline-primary-text"
      "switch-background-selected-default"
      "checkbox-background-selected-default"
      "checkbox-border-selected-default"
      "radio-background-selected-default"
      "radio-border-selected-default"
      "slider-indicator-background"
      "tabs-indicator-default"
      "reaction-text-reacted-default"
      "reaction-border-reacted-default"
    ] hex.fg
    // each [
      "control-primary-text-default"
      "control-primary-text-hover"
      "control-primary-text-active"
      "control-primary-icon-default"
      "control-primary-icon-hover"
      "control-primary-icon-active"
      "control-critical-primary-text-default"
      "control-critical-primary-text-hover"
      "control-critical-primary-text-active"
      "control-critical-primary-icon-default"
      "control-critical-primary-icon-hover"
      "control-critical-primary-icon-active"
      "control-connected-text-default"
      "control-connected-text-hover"
      "control-connected-text-active"
      "control-connected-icon-default"
      "control-connected-icon-hover"
      "control-connected-icon-active"
      "switch-thumb-background-selected-default"
      "checkbox-icon-active"
      "radio-foreground-active"
      "badge-notification-text"
      "badge-critical-text"
      "badge-warning-text"
      "badge-success-text"
      "badge-primary-text"
    ] hex.onAccent
    // {
      control-secondary-background-default = hex.surface;
      control-secondary-background-hover = hex.line;
      control-secondary-background-active = hex.base0F;
      control-critical-primary-background-default = hex.alert;
      control-critical-primary-background-hover = alpha "alert" "d9";
      control-critical-primary-background-active = alpha "alert" "bf";
      control-critical-secondary-text-default = hex.alert;
      control-critical-secondary-text-hover = hex.alert;
      control-critical-secondary-text-active = hex.alert;
      control-critical-secondary-icon-default = hex.alert;
      control-critical-secondary-icon-hover = hex.alert;
      control-critical-secondary-icon-active = hex.alert;
      control-critical-secondary-background-default = hex.surface;
      control-critical-secondary-background-hover = alpha "alert" "26";
      control-critical-secondary-background-active = alpha "alert" "33";
      control-connected-background-default = hex.ok;
      control-connected-background-hover = alpha "ok" "d9";
      control-connected-background-active = alpha "ok" "bf";
      switch-background-default = hex.line;
      switch-background-hover = hex.base0F;
      switch-thumb-background-default = hex.dim;
      checkbox-border-default = hex.base0F;
      radio-border-default = hex.base0F;
      slider-track-background = hex.line;
      progressbar-track-background = hex.line;
      reaction-background-default = hex.panel;
      reaction-background-hover = hex.surface;
      reaction-background-reacted-default = alpha "fg" "26";
      reaction-background-reacted-hover = alpha "fg" "33";
    };

  feedback =
    each [
      "text-feedback-critical"
      "icon-feedback-critical"
      "icon-feedback-notification"
      "border-feedback-critical"
      "background-feedback-notification"
      "badge-notification-background"
      "badge-critical-background"
      "input-text-error-default"
      "status-danger"
      "status-dnd"
      "icon-status-dnd"
      "text-status-dnd"
      "icon-voice-disconnected"
      "text-voice-disconnected"
      "notice-text-critical"
      "inlinenotice-border-critical"
      "toast-critical-border"
      "togglebutton-critical-icon-default"
      "togglebutton-critical-icon-selected"
    ] hex.alert
    // each [
      "text-feedback-warning"
      "icon-feedback-warning"
      "border-feedback-warning"
      "badge-warning-background"
      "status-warning"
      "status-idle"
      "icon-status-idle"
      "text-status-idle"
      "notice-text-warning"
      "inlinenotice-border-warning"
    ] hex.warn
    // each [
      "text-feedback-positive"
      "icon-feedback-positive"
      "border-feedback-positive"
      "badge-success-background"
      "status-positive"
      "status-online"
      "status-speaking"
      "icon-status-online"
      "text-status-online"
      "icon-voice-connected"
      "icon-voice-speaking"
      "text-voice-connected"
      "text-voice-speaking"
      "notice-text-positive"
      "inlinenotice-border-positive"
      "toast-success-border"
    ] hex.ok
    // each [
      "text-feedback-info"
      "icon-feedback-info"
      "border-feedback-info"
      "inlinenotice-border-info"
      "status-offline"
      "icon-status-offline"
      "text-status-offline"
    ] hex.dim
    // {
      background-feedback-critical = alpha "alert" "1f";
      background-feedback-warning = alpha "warn" "1a";
      background-feedback-positive = alpha "ok" "26";
      background-feedback-info = alpha "fg" "14";
      notice-background-critical = alpha "alert" "1f";
      notice-background-warning = alpha "warn" "1a";
      notice-background-positive = alpha "ok" "26";
      notice-background-info = alpha "fg" "14";
      toast-critical-background = hex.panel;
      toast-success-background = hex.panel;
      badge-primary-background = hex.accent;
      badge-notification-border = hex.bg;
    };

  code = {
    background-code = hex.panel;
    background-code-addition = alpha "ok" "26";
    background-code-deletion = alpha "alert" "1f";
    text-code = hex.fg;
    text-code-addition = hex.ok;
    text-code-deletion = hex.alert;
    text-code-error = hex.alert;
    text-code-variable = hex.base08;
    text-code-tag = hex.base08;
    text-code-attribute = hex.base09;
    text-code-type = hex.base0A;
    text-code-namespace = hex.base0A;
    text-code-builtin = hex.base0C;
    text-code-property = hex.base0C;
    text-code-link = hex.base0C;
    text-code-title = hex.base0D;
    text-code-section = hex.base0D;
    text-code-keyword = hex.base0E;
    text-code-operator = hex.base05;
    text-code-decorator = hex.base0B;
    text-code-comment = hex.base0D;
    textbox-markdown-syntax = hex.base0D;
    ansi-black = hex.base0F;
    ansi-red = hex.base08;
    ansi-green = hex.base0B;
    ansi-yellow = hex.base0A;
    ansi-blue = hex.base0D;
    ansi-magenta = hex.base0E;
    ansi-cyan = hex.base0C;
    ansi-white = hex.base05;
    ansi-bright-black = hex.base0D;
    ansi-bright-red = hex.base08;
    ansi-bright-green = hex.base0B;
    ansi-bright-yellow = hex.base0A;
    ansi-bright-blue = hex.base0D;
    ansi-bright-magenta = hex.base0E;
    ansi-bright-cyan = hex.base0C;
    ansi-bright-white = hex.base07;
  };

  tokens = aliases // surfaces // borders // text // states // controls // feedback // code;
in
''
  /*
   * @name ${palette.name}
   * @description Pure black with gray text, orange alerts and teal for online
   * @author paul_wtf
   * @mode dark
   */
  :root {
  ${lib.concatStrings (lib.mapAttrsToList (name: color: "  --${name}: ${color};\n") tokens)}}
''
