require "test_helper"

# #2295 (Rest): ffprobe und yt-dlp rufen die Adresse selbst ab — vor dem Start
# dieselbe Zielprüfung wie bei jedem Abruf (SafeHttp). Vorher: internes Netz und
# file:// erreichbar, kein Zeitlimit.
class MedienSafeHttp2295Test < ActiveSupport::TestCase
  test "SafeHttp.pruefe_url! sperrt internes Netz und fremde Schemata" do
    assert_raises(SafeHttp::Blocked) { SafeHttp.pruefe_url!("http://127.0.0.1/x.mp3") }
    assert_raises(SafeHttp::Blocked) { SafeHttp.pruefe_url!("http://[::1]/x") }
    assert_raises(SafeHttp::Error)   { SafeHttp.pruefe_url!("file:///etc/passwd") }
    assert_raises(SafeHttp::Error)   { SafeHttp.pruefe_url!("nicht mal eine adresse") }
  end

  test "Sonde startet ffprobe nicht, wenn das Ziel gesperrt ist" do
    gelaufen = Dir.mktmpdir
    stub = File.join(gelaufen, "ffprobe")
    File.write(stub, "#!/usr/bin/env bash\necho lief >> #{gelaufen}/spur\nexit 1\n")
    File.chmod(0o755, stub)
    with_env("FFPROBE_BIN" => stub) do
      assert_raises(SafeHttp::Blocked) { Inbox::Audio::Sonde.call("http://127.0.0.1:8080/a.mp3") }
    end
    assert_not File.exist?("#{gelaufen}/spur"), "ffprobe darf nicht gestartet worden sein"
  ensure
    FileUtils.rm_rf(gelaufen)
  end

  test "YtDlp prueft vor jedem Abruf" do
    %i[fetch_metadata].each do |m|
      assert_raises(SafeHttp::Blocked) { Inbox::Yt::YtDlp.public_send(m, "http://10.0.0.5/video") }
    end
    Dir.mktmpdir do |dir|
      assert_raises(SafeHttp::Blocked) { Inbox::Yt::YtDlp.download_audio("http://192.168.1.1/v", dir) }
      assert_raises(SafeHttp::Blocked) { Inbox::Yt::YtDlp.download_subtitles("http://169.254.169.254/v", dir) }
    end
  end

  private

  def with_env(werte)
    alt = werte.keys.index_with { |k| ENV[k] }
    werte.each { |k, v| ENV[k] = v }
    yield
  ensure
    alt.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
  end
end
