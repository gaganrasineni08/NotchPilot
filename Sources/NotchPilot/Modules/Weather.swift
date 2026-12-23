import SwiftUI
import AppKit
import CoreLocation

struct WeatherHour: Identifiable { let id = UUID(); let label: String; let temp: Double; let code: Int; let isDay: Bool }
struct WeatherDay: Identifiable { let id = UUID(); let label: String; let high: Double; let low: Double; let code: Int }

/// Forecast from Open-Meteo (free, no key). Only the city you type, or your rough location if you ask for it, is sent.
final class WeatherStore: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = WeatherStore()

    @Published var place = prefs.string(forKey: "weatherPlace") ?? ""
    @Published var temp: Double?
    @Published var feels: Double?
    @Published var code = 0
    @Published var isDay = true
    @Published var wind: Double = 0
    @Published var humidity: Double = 0
    @Published var high: Double?
    @Published var low: Double?
    @Published var sunrise = ""
    @Published var sunset = ""
    /// How far the sun has travelled between sunrise (0) and sunset (1) at that place; nil at night.
    @Published var sun: Double?
    @Published var hours: [WeatherHour] = []
    @Published var days: [WeatherDay] = []
    @Published var status = ""
    @Published var updated: Date?
    @Published var locating = false
    private var timer: Timer?
    private var locator: CLLocationManager?

    // MARK: "Use my location"

    func useMyLocation() {
        let l = locator ?? CLLocationManager()
        locator = l
        l.delegate = self
        l.desiredAccuracy = kCLLocationAccuracyKilometer
        locating = true
        status = ""
        switch l.authorizationStatus {
        case .notDetermined: l.requestWhenInUseAuthorization()
        case .denied, .restricted: locationFailed("Location is off for NotchPilot in Privacy & Security")
        default: l.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        guard locating else { return }
        switch m.authorizationStatus {
        case .notDetermined: break
        case .denied, .restricted: locationFailed("Location is off for NotchPilot in Privacy & Security")
        default: m.requestLocation()
        }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard locating, let l = locs.last else { return }
        locating = false
        // About a kilometre is plenty for weather.
        let lat = (l.coordinate.latitude * 100).rounded() / 100, lon = (l.coordinate.longitude * 100).rounded() / 100
        CLGeocoder().reverseGeocodeLocation(l) { marks, _ in
            let place = marks?.first
            let city = place?.locality ?? place?.administrativeArea ?? "My location"
            let name = [city, place?.isoCountryCode].compactMap { $0 }.joined(separator: ", ")
            DispatchQueue.main.async {
                let d = prefs
                AppSettings.shared.weatherCity = city
                d.set(lat, forKey: "weatherLat"); d.set(lon, forKey: "weatherLon")
                d.set(city, forKey: "weatherCityKey"); d.set(name, forKey: "weatherPlace")
                self.place = name
                self.fetch(lat: lat, lon: lon)
            }
        }
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        locationFailed("Couldn't find your location. Type a city instead")
    }

    private func locationFailed(_ s: String) {
        DispatchQueue.main.async { self.locating = false; self.status = s }
    }

    /// Sky colours for the current conditions.
    static func gradient(_ code: Int, day: Bool) -> [Color] {
        if !day {
            return code <= 2 ? [Color(hex: "#1B2A6B"), Color(hex: "#5B3FA8")] : [Color(hex: "#1D2740"), Color(hex: "#3C4A6B")]
        }
        switch code {
        case 0, 1: return [Color(hex: "#1E8BFF"), Color(hex: "#6FD6FF")]
        case 2: return [Color(hex: "#3C82D8"), Color(hex: "#8FC1EA")]
        case 3, 45, 48: return [Color(hex: "#5A6B82"), Color(hex: "#93A3B8")]
        case 71...77, 85, 86: return [Color(hex: "#6E9CC9"), Color(hex: "#C9E1F5")]
        case 95...99: return [Color(hex: "#3B2F73"), Color(hex: "#7A5CC7")]
        default: return [Color(hex: "#2F5E8F"), Color(hex: "#5E93C4")]
        }
    }

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 15 * 60, repeats: true) { [weak self] _ in self?.refresh() }
    }

    var unit: String { AppSettings.shared.fahrenheit ? "°F" : "°C" }

    func setCity(_ city: String) {
        AppSettings.shared.weatherCity = city
        prefs.removeObject(forKey: "weatherLat")
        refresh()
    }

    func refresh() {
        let city = AppSettings.shared.weatherCity.trimmingCharacters(in: .whitespaces)
        guard !city.isEmpty else { status = "Set your city"; return }
        let d = prefs
        if d.object(forKey: "weatherLat") != nil, d.string(forKey: "weatherCityKey") == city {
            fetch(lat: d.double(forKey: "weatherLat"), lon: d.double(forKey: "weatherLon"))
            return
        }
        status = "Finding \(city)…"
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [URLQueryItem(name: "name", value: city), URLQueryItem(name: "count", value: "1")]
        get(c.url!) { obj in
            guard let r = (obj?["results"] as? [[String: Any]])?.first,
                  let lat = r["latitude"] as? Double, let lon = r["longitude"] as? Double else {
                self.status = "Couldn't find “\(city)”"; return
            }
            let name = [r["name"] as? String, r["country_code"] as? String].compactMap { $0 }.joined(separator: ", ")
            d.set(lat, forKey: "weatherLat"); d.set(lon, forKey: "weatherLon"); d.set(city, forKey: "weatherCityKey")
            d.set(name, forKey: "weatherPlace")
            self.place = name
            self.fetch(lat: lat, lon: lon)
        }
    }

    private func fetch(lat: Double, lon: Double) {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            .init(name: "latitude", value: String(lat)), .init(name: "longitude", value: String(lon)),
            .init(name: "current", value: "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,is_day,relative_humidity_2m"),
            .init(name: "hourly", value: "temperature_2m,weather_code,is_day"),
            .init(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset"),
            .init(name: "timezone", value: "auto"), .init(name: "forecast_days", value: "6"),
            .init(name: "temperature_unit", value: AppSettings.shared.fahrenheit ? "fahrenheit" : "celsius"),
        ]
        get(c.url!) { obj in
            guard let obj, let cur = obj["current"] as? [String: Any] else { self.status = "Weather unavailable"; return }
            self.temp = cur["temperature_2m"] as? Double
            self.feels = cur["apparent_temperature"] as? Double
            self.code = cur["weather_code"] as? Int ?? 0
            self.isDay = (cur["is_day"] as? Int ?? 1) == 1
            self.wind = cur["wind_speed_10m"] as? Double ?? 0
            self.humidity = cur["relative_humidity_2m"] as? Double ?? 0
            let now = cur["time"] as? String ?? ""

            if let h = obj["hourly"] as? [String: Any], let times = h["time"] as? [String],
               let temps = h["temperature_2m"] as? [Double], let codes = h["weather_code"] as? [Int] {
                let days = h["is_day"] as? [Int] ?? []
                let start = times.firstIndex { $0 >= String(now.prefix(13)) } ?? 0
                self.hours = (start..<min(start + 10, times.count)).map { i in
                    WeatherHour(label: i == start ? "Now" : Self.clock(String(times[i].suffix(5)), minutes: false),
                                temp: temps[i], code: codes[i], isDay: i < days.count ? days[i] == 1 : true)
                }
            }
            if let dd = obj["daily"] as? [String: Any], let times = dd["time"] as? [String],
               let hi = dd["temperature_2m_max"] as? [Double], let lo = dd["temperature_2m_min"] as? [Double],
               let codes = dd["weather_code"] as? [Int] {
                let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
                self.days = times.indices.map { i in
                    let label = i == 0 ? "Today" : (f.date(from: times[i]).map { $0.formatted(.dateTime.weekday(.abbreviated)) } ?? "")
                    return WeatherDay(label: label, high: hi[i], low: lo[i], code: codes[i])
                }
                self.high = hi.first
                self.low = lo.first
                self.sunrise = ((dd["sunrise"] as? [String])?.first).map { Self.clock(String($0.suffix(5)), minutes: true) } ?? ""
                self.sunset = ((dd["sunset"] as? [String])?.first).map { Self.clock(String($0.suffix(5)), minutes: true) } ?? ""
            }
            if let dd = obj["daily"] as? [String: Any], let r = Self.minutes((dd["sunrise"] as? [String])?.first),
               let e = Self.minutes((dd["sunset"] as? [String])?.first), let n = Self.minutes(now), e > r, n >= r, n <= e {
                self.sun = Double(n - r) / Double(e - r)
            } else { self.sun = self.isDay ? 0.5 : nil }
            self.updated = Date()
            self.status = ""
        }
    }

    private func get(_ url: URL, done: @escaping ([String: Any]?) -> Void) {
        URLSession.shared.dataTask(with: url) { data, _, _ in
            let obj = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            DispatchQueue.main.async { done(obj) }
        }.resume()
    }

    /// Minutes since midnight from "2026-05-01T18:05".
    private static func minutes(_ stamp: String?) -> Int? {
        let p = (stamp ?? "").suffix(5).split(separator: ":").compactMap { Int($0) }
        return p.count == 2 ? p[0] * 60 + p[1] : nil
    }

    /// "18:05" in the way this Mac writes times ("6:05 PM", "18:05").
    static func clock(_ hhmm: String, minutes: Bool) -> String {
        let p = hhmm.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2, let d = Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: Date()) else { return hhmm }
        return minutes ? d.formatted(date: .omitted, time: .shortened) : d.formatted(.dateTime.hour())
    }

    static func symbol(_ code: Int, day: Bool = true) -> String {
        switch code {
        case 0: return day ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return day ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 61...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    static func describe(_ code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51...57: return "Drizzle"
        case 61...67: return "Rain"
        case 71...77: return "Snow"
        case 80...82: return "Showers"
        case 85, 86: return "Snow showers"
        case 95...99: return "Thunderstorm"
        default: return "—"
        }
    }
}

func deg(_ v: Double?) -> String { v.map { "\(Int($0.rounded()))°" } ?? "—" }
