{ nixcord, ... }:
{
  imports = [ nixcord.homeModules.nixcord ];
  programs.nixcord = {
    enable = true;

    discord.vencord.enable = true;
    discord.phoenix.enable = true;
    discord.phoenix.sunbird.enable = true;
    # The Sunbird catalog's other plugins are WASM, which nixcord can't install.
    discord.phoenix.sunbird.plugins.show-me-your-name = ../shared/sunbird/show-me-your-name.js;

    # Screensharing/Go-Live: Discord previously ran under XWayland and thus used
    # X11 screen capture instead of the Wayland PipeWire portal -> xdg-desktop-portal
    # (hyprland-share-picker) was never invoked, no source picker appeared.
    # Force native Wayland + PipeWire capturer so that getDisplayMedia goes through
    # the portal and the source picker appears.
    discord.commandLineArgs = [
      "--enable-features=UseOzonePlatform,WebRTCPipeWireCapturer"
      "--ozone-platform=wayland"
    ];

    # Theming
    config = {
      useQuickCss = true;
      themeLinks = [
        "https://catppuccin.github.io/discord/dist/catppuccin-mocha-teal.theme.css"
      ];
      frameless = false;

      plugins = {
        betterRoleDot.enable = true;
        betterSessions.enable = true;
        betterSettings.enable = true;
        betterUploadButton.enable = true;
        biggerStreamPreview.enable = true;
        callTimer.enable = true;
        characterCounter.enable = true;
        clearUrls.enable = true;
        copyFileContents.enable = true;
        copyUserUrls.enable = true;
        crashHandler.enable = true;
        dearrow.enable = true;
        experiments.enable = true;
        expressionManager.enable = true;
        fixCodeblockGap.enable = true;
        fixImagesQuality.enable = true;
        forceOwnerCrown.enable = true;
        loadingQuotes.enable = true;
        memberCount.enable = true;
        mentionAvatars.enable = true;
        messageLinkEmbeds.enable = true;
        messageLogger.enable = true;
        noMosaic.enable = true;
        onePingPerDm.enable = true;
        # nixcord warns it was renamed to cursorBuddy, but that rename is Equicord-only.
        oneko.enable = true;
        openInApp.enable = true;
        permissionFreeWill.enable = true;
        permissionsViewer.enable = true;
        petpet.enable = true;
        platformIndicators.enable = true;
        previewMessage.enable = true;
        relationshipNotifier.enable = true;
        roleColorEverywhere.enable = true;
        serverInfo.enable = true;
        shikiCodeblocks.enable = true;
        showConnections.enable = true;
        showHiddenChannels.enable = true;
        showHiddenThings.enable = true;
        showMeYourName.enable = true;
        silentMessageToggle.enable = true;
        translate.enable = true;
        typingIndicator.enable = true;
        typingTweaks.enable = true;
        unindent.enable = true;
        userVoiceShow.enable = true;
        validUser.enable = true;
        vencordToolbox.enable = true;
        viewIcons.enable = true;
        whoReacted.enable = true;
      };
    };
  };
}
