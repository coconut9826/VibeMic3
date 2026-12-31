cask "vibe-mic-3" do
  version "0.1.4"
  sha256 "03178c05b5b8e181f46412f83a2542543fad27af712c7e9d2f31b044738676c1"

  url "https://github.com/coconut9826/VibeMic3/releases/download/v#{version}/VibeMic3-v#{version}-macOS-arm64.zip"
  name "Vibe Mic 3"
  desc "Map DJI Mic 3 Bluetooth button presses to keyboard shortcuts"
  homepage "https://github.com/coconut9826/VibeMic3"

  depends_on arch: :arm64
  depends_on macos: ">= :sonoma"

  app "Vibe Mic 3.app"
end
