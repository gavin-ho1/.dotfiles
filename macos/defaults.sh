#!/usr/bin/env bash
# macOS preferences. Log out and back in afterwards for everything to apply.
set -euo pipefail

# General
defaults write NSGlobalDomain AppleInterfaceStyle -string "Dark"
defaults write NSGlobalDomain AppleShowAllExtensions -bool true
defaults write NSGlobalDomain AppleShowScrollBars -string "Automatic"
defaults write NSGlobalDomain NSAutomaticWindowAnimationsEnabled -bool false
defaults write NSGlobalDomain NSAutomaticCapitalizationEnabled -bool true
defaults write NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool false
defaults write NSGlobalDomain NSAutomaticSpellingCorrectionEnabled -bool true

# Keyboard: fast key repeat, no press-and-hold accent menu
defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false
defaults write NSGlobalDomain InitialKeyRepeat -int 15
defaults write NSGlobalDomain KeyRepeat -int 2
defaults write NSGlobalDomain com.apple.keyboard.fnState -bool false

# Trackpad: tap to click, two-finger right click, non-natural scrolling
defaults write NSGlobalDomain com.apple.swipescrolldirection -bool false
defaults write NSGlobalDomain com.apple.trackpad.scaling -float 1.5
defaults write com.apple.AppleMultitouchTrackpad Clicking -bool true
defaults write com.apple.AppleMultitouchTrackpad Dragging -bool false
defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerDrag -bool false
defaults write com.apple.AppleMultitouchTrackpad TrackpadRightClick -bool true
defaults write com.apple.AppleMultitouchTrackpad TrackpadFourFingerHorizSwipeGesture -int 2
defaults write com.apple.AppleMultitouchTrackpad TrackpadFourFingerVertSwipeGesture -int 0

# Dock: tiny and effectively never shown (the window manager handles everything)
defaults write com.apple.dock autohide -bool true
defaults write com.apple.dock autohide-delay -float 999999
defaults write com.apple.dock autohide-time-modifier -float 0
defaults write com.apple.dock tilesize -int 16
defaults write com.apple.dock orientation -string "bottom"
defaults write com.apple.dock launchanim -bool false
defaults write com.apple.dock mineffect -string "scale"
defaults write com.apple.dock show-process-indicators -bool false
defaults write com.apple.dock mru-spaces -bool false
defaults write com.apple.dock expose-group-apps -bool true
defaults write com.apple.dock wvous-br-corner -int 1
defaults write com.apple.dock wvous-br-modifier -int 0

# Finder: list view, search the current folder, no desktop icons
defaults write com.apple.finder CreateDesktop -bool false
defaults write com.apple.finder FXDefaultSearchScope -string "SCcf"
defaults write com.apple.finder FXPreferredViewStyle -string "Nlsv"
defaults write com.apple.finder ShowHardDrivesOnDesktop -bool false
defaults write com.apple.finder ShowSidebar -bool true

# System keyboard shortcuts (Mission Control, Spotlight, screenshots, ...)
defaults import com.apple.symbolichotkeys "$(dirname "$0")/com.apple.symbolichotkeys.plist"

killall Dock Finder SystemUIServer 2>/dev/null || true
echo "Done. Log out and back in for keyboard and trackpad changes."
