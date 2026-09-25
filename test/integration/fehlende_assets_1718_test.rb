require "test_helper"

# #1720 (aus immoOS #1718): Ein 404 unter /assets/ darf nicht gecacht werden — sonst
# behält der Browser (über Cloudflares „Browser Cache TTL") das 404 bis zu vier
# Stunden, auch wenn die Datei längst wieder da ist.
class FehlendeAssets1718Test < ActionDispatch::IntegrationTest
  test "#1720 (immoOS #1718): fehlende Programmdatei kommt mit no-store" do
    get "/assets/controllers/gibt_es_nicht_controller-deadbeef.js"
    assert_response :not_found
    assert_equal "no-store", response.headers["cache-control"]
  end

  test "#1720 (immoOS #1718): andere 404 bleiben unberührt" do
    get "/gibt-es-nicht-1718"
    assert_response :not_found
    assert_not_equal "no-store", response.headers["cache-control"]
  end

  test "#1720 (immoOS #1718): die Middleware fasst nur 404 unter /assets/ an" do
    app = ->(_env) { [ 200, { "cache-control" => "public, max-age=31536000, immutable" }, [ "x" ] ] }
    status, headers, = FehlendeAssetsNichtCachen.new(app).call("PATH_INFO" => "/assets/application-1.css")
    assert_equal 200, status
    assert_equal "public, max-age=31536000, immutable", headers["cache-control"],
                 "vorhandene Dateien behalten ihr langes Caching"
  end
end
