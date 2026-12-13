defmodule LumenViaeWeb.BotDetectionTest do
  use ExUnit.Case, async: true

  alias LumenViaeWeb.BotDetection

  describe "agents that are bots" do
    test "the crawlers that announce themselves" do
      for agent <- [
            "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)",
            "Mozilla/5.0 (compatible; bingbot/2.0; +http://www.bing.com/bingbot.htm)",
            "Mozilla/5.0 (compatible; AhrefsBot/7.0; +http://ahrefs.com/robot/)",
            "Mozilla/5.0 (compatible; SemrushBot/7~bl)",
            "GPTBot/1.0",
            "ClaudeBot/1.0",
            "facebookexternalhit/1.1"
          ] do
        assert BotDetection.bot?(agent), "expected a bot: #{agent}"
      end
    end

    test "the HTTP clients that show up when something is scripted" do
      for agent <- [
            "curl/8.4.0",
            "Wget/1.21.3",
            "python-requests/2.31.0",
            "Go-http-client/2.0",
            "PostmanRuntime/7.36.0",
            "node-fetch/1.0"
          ] do
        assert BotDetection.bot?(agent), "expected a bot: #{agent}"
      end
    end

    test "an Android HTTP library's default agent" do
      # Why the Android app must send an agent of its own: left at OkHttp's
      # default, every completion it records would be refused as scripted.
      assert BotDetection.bot?("okhttp/4.12.0")
    end

    test "browsers an agent or a test drives" do
      for agent <- [
            # The Claude desktop app's own browser, December 2026
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Claude/19.9903.1 Chrome/156.0.8078.129 Safari/537.36",
            "Mozilla/5.0 AppleWebKit/537.36 (KHTML, like Gecko; compatible; Claude-User/1.0; +Claude-User@anthropic.com)",
            "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) HeadlessChrome/143.0.0.0 Safari/537.36",
            "Mozilla/5.0 (compatible; OAI-SearchBot/1.0; +https://openai.com/searchbot)",
            "Mozilla/5.0 Playwright/1.50",
            "Mozilla/5.0 Chrome-Lighthouse",
            "HTTPie/3.2.2",
            "undici",
            "node"
          ] do
        assert BotDetection.bot?(agent), "expected a bot: #{agent}"
      end
    end

    test "an unknown crawler that formats its agent conventionally" do
      assert BotDetection.bot?("SomeNewThing-bot/1.0")
      assert BotDetection.bot?("Mozilla/5.0 (compatible; spider; +http://example.com)")
    end
  end

  describe "agents that are people" do
    test "the browsers" do
      for agent <- [
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36",
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.2 Mobile/15E148 Safari/604.1",
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:121.0) Gecko/20100101 Firefox/121.0"
          ] do
        refute BotDetection.bot?(agent), "expected a person: #{agent}"
      end
    end

    test "the iOS app's own agent" do
      refute BotDetection.bot?("LumenViae/1.2 CFNetwork/1494.0.7 Darwin/23.4.0")
    end

    test "the Android app's own agent, and Android's stock one" do
      # The Android app names itself (decision D4 of the Android backend
      # plan). Dalvik's agent is what Android's own HTTP stack sends.
      for agent <- [
            "LumenViae-Android/1.0.0 (Android 14; Pixel 8)",
            "Dalvik/2.1.0 (Linux; U; Android 14; Pixel 8 Build/AP2A.240805.005)"
          ] do
        refute BotDetection.bot?(agent), "expected a person: #{agent}"
      end
    end

    test "a phone whose model name happens to end in bot" do
      # The reason the generic match is left-bounded. A bare substring test
      # would throw away every Rosary prayed on one of these.
      refute BotDetection.bot?("Mozilla/5.0 (Linux; Android 10; Cubot X30) AppleWebKit/537.36")
    end

    test "a missing agent is unknown rather than accused" do
      refute BotDetection.bot?(nil)
      refute BotDetection.bot?("")
    end
  end
end
