class ZhGuard < Formula
  desc "中文终端输入守卫：回车前提示全角标点、1/l 混淆和漏空格"
  homepage "https://github.com/ioikkk/zh-guard"
  url "https://github.com/ioikkk/zh-guard/archive/refs/tags/v0.1.1.tar.gz"
  sha256 "REPLACE_WITH_RELEASE_SHA256"
  license "MIT"

  def install
    prefix.install "zh-guard.zsh"
    prefix.install "zh-guard.plugin.zsh" if File.exist?("zh-guard.plugin.zsh")
  end

  def caveats
    <<~EOS
      把下面这行加进 ~/.zshrc 的最后：
        source "#{opt_prefix}/zh-guard.zsh"
    EOS
  end

  test do
    assert_predicate prefix/"zh-guard.zsh", :exist?
  end
end
