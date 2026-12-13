#!/usr/bin/ruby
# Sets up what selling needs in App Store Connect, from store/listing.json:
#   - the app free, and available in every territory
#   - a consumable in-app purchase per tip ("Buy the dev a drink"), each with its
#     en-US name and description, its US price (other territories follow Apple's
#     equalised prices), every territory, and the review screenshot App Review asks
#     for (build/store_screenshots/tip-jar-review.png).
#
#   set -a; . tools/release.conf; set +a; ruby tools/store_setup.rb
#
# Safe to run again: what exists is updated or left alone. Nothing is submitted
# for review; a first in-app purchase goes in with the next app version.
require "digest"
require_relative "asc"

ROOT = File.expand_path("..", __dir__)
LISTING = JSON.parse(File.read(File.join(ROOT, "store/listing.json")))
REVIEW_SHOT = File.join(ROOT, "build/store_screenshots/tip-jar-review.png")
APP = ASC.env("ASC_APP_ID")

# GET that answers nil for a resource that doesn't exist, instead of aborting.
def find(path)
  uri = URI("https://#{ASC::HOST}/#{path}")
  res = Net::HTTP.start(uri.host, 443, use_ssl: true) do |http|
    req = Net::HTTP::Get.new(uri)
    req["Authorization"] = "Bearer #{ASC.token}"
    http.request(req)
  end
  return nil if res.code == "404"
  abort("GET #{path}: #{res.code} #{res.body}") unless res.code.start_with?("2")
  JSON.parse(res.body)["data"]
end

def territories
  @territories ||= ASC.get("v1/territories?limit=200")["data"].map { |t| t["id"] }
end

def app_free
  point = ASC.get("v1/apps/#{APP}/appPricePoints?filter[territory]=USA&limit=200")["data"]
    .find { |p| p["attributes"]["customerPrice"].to_f.zero? } or abort("no free price point")
  ASC.request("post", "v1/appPriceSchedules", {data: {type: "appPriceSchedules",
    relationships: {
      app: {data: {type: "apps", id: APP}},
      baseTerritory: {data: {type: "territories", id: "USA"}},
      manualPrices: {data: [{type: "appPrices", id: "${free}"}]}}},
    included: [{type: "appPrices", id: "${free}", attributes: {startDate: nil},
      relationships: {appPricePoint: {data: {type: "appPricePoints", id: point["id"]}}}}]})
  puts "✓ The app is free"
end

def app_everywhere
  return puts("  (the app's availability is already set)") if find("v1/apps/#{APP}/appAvailabilityV2")
  refs = territories.map { |t| {type: "territoryAvailabilities", id: "${#{t}}"} }
  included = territories.map { |t| {type: "territoryAvailabilities", id: "${#{t}}",
    attributes: {available: true}, relationships: {territory: {data: {type: "territories", id: t}}}} }
  ASC.request("post", "v2/appAvailabilities", {data: {type: "appAvailabilities",
    attributes: {availableInNewTerritories: true},
    relationships: {app: {data: {type: "apps", id: APP}}, territoryAvailabilities: {data: refs}}},
    included: included})
  puts "✓ The app is available in all #{territories.size} territories"
end

def tip(t)
  iap = ASC.get("v1/apps/#{APP}/inAppPurchasesV2?filter[productId]=#{t["id"]}")["data"].first
  attrs = {name: t["reference"], reviewNote: LISTING["tip_review_note"], familySharable: false}
  if iap
    ASC.request("patch", "v2/inAppPurchases/#{iap["id"]}", {data: {type: "inAppPurchases", id: iap["id"], attributes: attrs}})
  else
    iap = ASC.request("post", "v2/inAppPurchases", {data: {type: "inAppPurchases",
      attributes: attrs.merge(productId: t["id"], inAppPurchaseType: "CONSUMABLE"),
      relationships: {app: {data: {type: "apps", id: APP}}}}})["data"]
  end
  id = iap["id"]

  loc_attrs = {name: t["name"], description: t["description"]}
  loc = ASC.get("v2/inAppPurchases/#{id}/inAppPurchaseLocalizations")["data"].find { |l| l["attributes"]["locale"] == "en-US" }
  if loc
    ASC.request("patch", "v1/inAppPurchaseLocalizations/#{loc["id"]}", {data: {type: "inAppPurchaseLocalizations", id: loc["id"], attributes: loc_attrs}})
  else
    ASC.request("post", "v1/inAppPurchaseLocalizations", {data: {type: "inAppPurchaseLocalizations",
      attributes: loc_attrs.merge(locale: "en-US"),
      relationships: {inAppPurchaseV2: {data: {type: "inAppPurchases", id: id}}}}})
  end

  point = ASC.get("v2/inAppPurchases/#{id}/pricePoints?filter[territory]=USA&limit=8000")["data"]
    .find { |p| p["attributes"]["customerPrice"] == t["price"] } or abort("no #{t["price"]} price point")
  ASC.request("post", "v1/inAppPurchasePriceSchedules", {data: {type: "inAppPurchasePriceSchedules",
    relationships: {
      inAppPurchase: {data: {type: "inAppPurchases", id: id}},
      baseTerritory: {data: {type: "territories", id: "USA"}},
      manualPrices: {data: [{type: "inAppPurchasePrices", id: "${price}"}]}}},
    included: [{type: "inAppPurchasePrices", id: "${price}", attributes: {startDate: nil},
      relationships: {inAppPurchasePricePoint: {data: {type: "inAppPurchasePricePoints", id: point["id"]}}}}]})

  unless find("v2/inAppPurchases/#{id}/inAppPurchaseAvailability")
    ASC.request("post", "v1/inAppPurchaseAvailabilities", {data: {type: "inAppPurchaseAvailabilities",
      attributes: {availableInNewTerritories: true},
      relationships: {
        inAppPurchase: {data: {type: "inAppPurchases", id: id}},
        availableTerritories: {data: territories.map { |c| {type: "territories", id: c} }}}}})
  end

  review_shot(id)
  puts "✓ #{t["name"]} (#{t["id"]}): $#{t["price"]}, everywhere, review screenshot"
end

# The screenshot App Review sees for a purchase: replaced each run.
def review_shot(id)
  abort("missing #{REVIEW_SHOT}") unless File.exist?(REVIEW_SHOT)
  old = find("v2/inAppPurchases/#{id}/appStoreReviewScreenshot")
  ASC.request("delete", "v1/inAppPurchaseAppStoreReviewScreenshots/#{old["id"]}") if old
  shot = ASC.request("post", "v1/inAppPurchaseAppStoreReviewScreenshots", {data: {type: "inAppPurchaseAppStoreReviewScreenshots",
    attributes: {fileName: File.basename(REVIEW_SHOT), fileSize: File.size(REVIEW_SHOT)},
    relationships: {inAppPurchaseV2: {data: {type: "inAppPurchases", id: id}}}}})["data"]
  data = File.binread(REVIEW_SHOT)
  shot["attributes"]["uploadOperations"].each do |op|
    uri = URI(op["url"])
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") do |http|
      req = Net::HTTP.const_get(op["method"].capitalize).new(uri)
      (op["requestHeaders"] || []).each { |h| req[h["name"]] = h["value"] }
      req.body = data.byteslice(op["offset"], op["length"])
      res = http.request(req)
      abort("review screenshot upload failed: #{res.code}") unless res.code.start_with?("2")
    end
  end
  ASC.request("patch", "v1/inAppPurchaseAppStoreReviewScreenshots/#{shot["id"]}", {data: {type: "inAppPurchaseAppStoreReviewScreenshots",
    id: shot["id"], attributes: {uploaded: true, sourceFileChecksum: Digest::MD5.hexdigest(data)}}})
end

app_free
app_everywhere
LISTING["tips"].each { |t| tip(t) }
