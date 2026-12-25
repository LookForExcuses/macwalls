class Macwalls < Formula
  include Language::Python::Virtualenv

  desc "Local Apple Silicon (MLX) futuristic wallpaper generator & Retina upscaler"
  homepage "https://github.com/LookForExcuses/macwalls"
  url "https://github.com/LookForExcuses/macwalls/archive/refs/tags/v0.1.1.tar.gz"
  sha256 "42d7cdd397c5fa6a3a10b0426287dc470410b74cd8c0a457a3b6f1003ae03761"
  license "MIT"

  depends_on :macos
  depends_on arch: :arm64
  depends_on "python@3.12"

  def install
    virtualenv_install_with_resources
    pkgshare.install "presets"
  end

  def caveats
    <<~EOS
      To enable local Apple Silicon MLX generation and dynamic .heic compilation:
        uv tool install --upgrade mflux
        brew tap mczachurski/wallpapper && brew install wallpapper

      Quick check:
        macwalls doctor
    EOS
  end

  test do
    assert_match "Apple Silicon", shell_output("#{bin}/macwalls doctor --json")
  end
end
