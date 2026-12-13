#!/usr/bin/ruby
# App Store Connect API helper for the release scripts. Plain Ruby (the macOS
# system one) so nothing needs installing.
#
#   ruby tools/asc.rb next-build      the next free build number for the app
#   ruby tools/asc.rb app-store-profile
#                                     make sure an App Store provisioning profile
#                                     exists for BUNDLE_ID, install it, print its name
#   ruby tools/asc.rb get <path>      raw GET, for poking at the API
#
# Reads ASC_KEY_ID, ASC_ISSUER, ASC_KEY_PATH and ASC_APP_ID from the
# environment (tools/release.conf sets them).
require "openssl"
require "base64"
require "json"
require "net/http"

module ASC
  HOST = "api.appstoreconnect.apple.com"

  def self.env(name)
    ENV[name].to_s.empty? ? abort("#{name} is not set (source tools/release.conf)") : ENV[name]
  end

  # A 10-minute ES256 token. The signature is the raw r||s pair, not the DER
  # OpenSSL returns.
  def self.token
    @token ||= begin
      key = OpenSSL::PKey.read(File.read(File.expand_path(env("ASC_KEY_PATH"))))
      b64 = ->(s) { Base64.urlsafe_encode64(s, padding: false) }
      now = Time.now.to_i
      head = b64.(JSON.dump(alg: "ES256", kid: env("ASC_KEY_ID"), typ: "JWT"))
      body = b64.(JSON.dump(iss: env("ASC_ISSUER"), iat: now, exp: now + 600, aud: "appstoreconnect-v1"))
      der = key.sign(OpenSSL::Digest::SHA256.new, "#{head}.#{body}")
      sig = OpenSSL::ASN1.decode(der).value.map { |i| i.value.to_s(2).rjust(32, "\0") }.join
      "#{head}.#{body}.#{b64.(sig)}"
    end
  end

  def self.request(method, path, body = nil)
    uri = URI("https://#{HOST}/#{path.sub(%r{^/}, "")}")
    Net::HTTP.start(uri.host, 443, use_ssl: true) do |http|
      req = Net::HTTP.const_get(method.capitalize).new(uri)
      req["Authorization"] = "Bearer #{token}"
      if body
        req["Content-Type"] = "application/json"
        req.body = JSON.dump(body)
      end
      res = http.request(req)
      data = res.body.to_s.empty? ? {} : JSON.parse(res.body)
      abort("#{method} #{path}: #{res.code} #{data["errors"]}") unless res.code.start_with?("2")
      data
    end
  end

  def self.get(path)
    request("get", path)
  end

  # Highest build number uploaded for the app, across every version, plus one.
  # App Store Connect rejects a reused number only after the upload, so it is
  # taken from Apple rather than from a counter in the repo.
  def self.next_build
    app = env("ASC_APP_ID")
    data = get("v1/builds?filter[app]=#{app}&sort=-uploadedDate&limit=50&fields[builds]=version")
    numbers = data["data"].map { |b| b["attributes"]["version"].to_i }
    (numbers.max || 0) + 1
  end

  # The App Store profile for BUNDLE_ID signed by the team's distribution
  # certificate, created when missing, installed where Xcode looks. Xcode's own
  # automatic export wants Apple's cloud-managed certificate, which an App
  # Manager key may not use, so the release signs manually with this.
  def self.app_store_profile
    bundle = env("BUNDLE_ID")
    name = "#{bundle} AppStore"
    ids = get("v1/bundleIds?filter[identifier]=#{bundle}")["data"]
    bundle_ref = ids.find { |b| b["attributes"]["identifier"] == bundle } or abort("bundle id #{bundle} is not registered")
    cert = get("v1/certificates?filter[certificateType]=DISTRIBUTION")["data"]
      .max_by { |c| c["attributes"]["expirationDate"] } or abort("no distribution certificate on the team")
    found = get("v1/profiles?filter[name]=#{URI.encode_www_form_component(name)}&filter[profileType]=IOS_APP_STORE")["data"]
    profile = found.find { |p| p["attributes"]["profileState"] == "ACTIVE" }
    unless profile
      profile = request("post", "v1/profiles", {data: {type: "profiles",
        attributes: {name: name, profileType: "IOS_APP_STORE"},
        relationships: {
          bundleId: {data: {type: "bundleIds", id: bundle_ref["id"]}},
          certificates: {data: [{type: "certificates", id: cert["id"]}]}}}})["data"]
    end
    a = profile["attributes"]
    dir = File.expand_path("~/Library/Developer/Xcode/UserData/Provisioning Profiles")
    Dir.mkdir(dir) unless Dir.exist?(dir)
    File.binwrite(File.join(dir, "#{a["uuid"]}.mobileprovision"), Base64.decode64(a["profileContent"]))
    a["name"]
  end
end

if __FILE__ == $0
  case ARGV[0]
  when "next-build" then puts ASC.next_build
  when "app-store-profile" then puts ASC.app_store_profile
  when "get" then puts JSON.pretty_generate(ASC.get(ARGV[1]))
  else abort("usage: asc.rb next-build | get <path>")
  end
end
