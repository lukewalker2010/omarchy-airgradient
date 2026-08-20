// AirGradient readings → display values, colors, and categories.
//
// The cloud API ("measures/current") reports metric values in SI units:
// PM in µg/m³, CO₂ in ppm, temperature in °C, humidity in %. It prefers
// the *_corrected fields when a sensor calibration is applied; this model
// does the same, falling back to the raw reading.

function num(value) {
  if (value === undefined || value === null || value === "") return null
  var n = Number(value)
  return isFinite(n) ? n : null
}

function str(value) {
  return value === undefined || value === null ? "" : String(value).trim()
}

// Normalize a "measures/current" JSON payload. Returns null when the body
// cannot be parsed, so callers can distinguish a malformed response from a
// genuine reading.
function parseReading(raw) {
  try {
    var data = JSON.parse(String(raw || ""))
    if (!data || typeof data !== "object") return null
    return {
      pm01: num(data.pm01),
      pm02: num(data.pm02),
      pm02Corrected: num(data.pm02_corrected),
      pm10: num(data.pm10),
      rco2: num(data.rco2),
      rco2Corrected: num(data.rco2_corrected),
      tvoc: num(data.tvoc),
      tvocIndex: num(data.tvocIndex),
      atmp: num(data.atmp),
      atmpCorrected: num(data.atmp_corrected),
      rhum: num(data.rhum),
      rhumCorrected: num(data.rhum_corrected),
      wifi: num(data.wifi),
      serialno: str(data.serialno),
      model: str(data.model),
      locationName: str(data.locationName),
      timestamp: str(data.timestamp)
    }
  } catch (e) {
    return null
  }
}

// Parse the bulk "locations/measures/current" response (an array of readings
// for every location on the account) into dropdown options. Returns null when
// the body is not the expected JSON array.
function parseLocations(raw) {
  var arr = []
  try {
    arr = JSON.parse(String(raw || ""))
  } catch (e) {
    return null
  }
  if (!Array.isArray(arr)) return null
  var out = []
  for (var i = 0; i < arr.length; i++) {
    var loc = arr[i]
    if (!loc || loc.locationId === undefined || loc.locationId === null) continue
    var name = str(loc.locationName)
    out.push({
      value: String(loc.locationId),
      label: (name !== "" ? name : "Location " + loc.locationId) + " (" + loc.locationId + ")"
    })
  }
  out.sort(function(a, b) { return a.label.localeCompare(b.label) })
  return out
}

// Standard exposure bands. `upTo` is inclusive. `neutral` metrics (those
// that are not an exposure index) get no color or category.
var METRICS = {
  pm02: {
    label: "PM2.5",
    unit: "µg/m³",
    shortUnit: "µg",
    decimal: 0,
    bands: [
      { upTo: 12.0, color: "#4caf50", label: "Good" },
      { upTo: 35.4, color: "#ffeb3b", label: "Moderate" },
      { upTo: 55.4, color: "#ff9800", label: "Unhealthy for Sensitive Groups" },
      { upTo: 150.4, color: "#f44336", label: "Unhealthy" },
      { upTo: 250.4, color: "#9c27b0", label: "Very Unhealthy" },
      { upTo: Infinity, color: "#7d1828", label: "Hazardous" }
    ]
  },
  pm10: {
    label: "PM10",
    unit: "µg/m³",
    shortUnit: "µg",
    decimal: 0,
    bands: [
      { upTo: 54.0, color: "#4caf50", label: "Good" },
      { upTo: 154.0, color: "#ffeb3b", label: "Moderate" },
      { upTo: 254.0, color: "#ff9800", label: "Unhealthy for Sensitive Groups" },
      { upTo: 354.0, color: "#f44336", label: "Unhealthy" },
      { upTo: 424.0, color: "#9c27b0", label: "Very Unhealthy" },
      { upTo: Infinity, color: "#7d1828", label: "Hazardous" }
    ]
  },
  rco2: {
    label: "CO₂",
    unit: "ppm",
    shortUnit: "ppm",
    decimal: 0,
    bands: [
      { upTo: 800, color: "#4caf50", label: "Good" },
      { upTo: 1200, color: "#ffeb3b", label: "Moderate" },
      { upTo: 2000, color: "#ff9800", label: "Elevated" },
      { upTo: Infinity, color: "#f44336", label: "High" }
    ]
  },
  tvocIndex: {
    label: "TVOC",
    unit: "",
    shortUnit: "",
    decimal: 0,
    bands: [
      { upTo: 100, color: "#4caf50", label: "Low" },
      { upTo: 200, color: "#ffeb3b", label: "Moderate" },
      { upTo: 400, color: "#ff9800", label: "High" },
      { upTo: Infinity, color: "#f44336", label: "Very High" }
    ]
  },
  atmp: {
    label: "Temperature",
    unit: "°F",
    shortUnit: "°F",
    decimal: 1,
    neutral: true
  },
  rhum: {
    label: "Humidity",
    unit: "%",
    shortUnit: "%",
    decimal: 0,
    neutral: true
  }
}

function metricDescriptor(metric) {
  return METRICS[String(metric || "")] || METRICS.pm02
}

function metricValue(reading, metric) {
  if (!reading) return null
  var descriptor = metricDescriptor(metric)
  var corrected = reading[metric + "Corrected"]
  var value = corrected !== null && corrected !== undefined ? corrected : reading[metric]
  if (value === undefined || value === null) return null
  // The API reports temperature in °C; display it in °F.
  if (metric === "atmp") value = (value * 9) / 5 + 32
  return value
}

function formatValue(value, metric) {
  if (value === null || value === undefined) return ""
  var descriptor = metricDescriptor(metric)
  var rounded = descriptor.decimal === 0 ? Math.round(value) : Math.round(value * 10) / 10
  return String(rounded)
}

// Bare value, e.g. "8" — used by the panel cards.
function valueText(reading, metric) {
  return formatValue(metricValue(reading, metric), metric)
}

// Compact value for the bar pill, e.g. "8µg", "442ppm", "75°F".
function shortText(reading, metric) {
  var value = metricValue(reading, metric)
  if (value === null) return ""
  var text = formatValue(value, metric)
  var descriptor = metricDescriptor(metric)
  return descriptor.shortUnit === "" ? text : text + descriptor.shortUnit
}

// Value with a spaced unit, e.g. "8 µg/m³" — used in the tooltip.
function fullText(reading, metric) {
  var value = metricValue(reading, metric)
  if (value === null) return ""
  var text = formatValue(value, metric)
  var descriptor = metricDescriptor(metric)
  return descriptor.unit === "" ? text : text + " " + descriptor.unit
}

function metricLabel(metric) {
  return metricDescriptor(metric).label
}

function metricUnit(metric) {
  return metricDescriptor(metric).unit
}

function isNeutral(metric) {
  return metricDescriptor(metric).neutral === true
}

function category(reading, metric) {
  var value = metricValue(reading, metric)
  if (value === null) return ""
  var descriptor = metricDescriptor(metric)
  if (descriptor.neutral) return ""
  var bands = descriptor.bands
  for (var i = 0; i < bands.length; i++)
    if (value <= bands[i].upTo) return bands[i].label
  return bands[bands.length - 1].label
}

// Exposure color for the bar dot and panel accents. Neutral metrics fall
// back to the theme accent so the pill stays legible in any theme.
function aqiColor(reading, metric, accent) {
  var value = metricValue(reading, metric)
  if (value === null) return ""
  var descriptor = metricDescriptor(metric)
  if (descriptor.neutral) return accent || ""
  var bands = descriptor.bands
  for (var i = 0; i < bands.length; i++)
    if (value <= bands[i].upTo) return bands[i].color
  return bands[bands.length - 1].color
}

// The metrics shown in the panel grid, in display order.
function metricList() {
  return ["pm02", "pm10", "rco2", "tvocIndex", "atmp", "rhum"]
}

// The metrics shown on the bar pill.
function barMetrics() {
  return ["pm02", "rco2", "atmp", "rhum"]
}

// Segments for the bar pill: { label, value, color }. Exposure metrics carry
// a label and a colored dot; temperature and humidity carry just a compact
// value ("75°F", "45%") so the pill stays readable.
function barSegments(reading, accent) {
  if (!reading) return []
  var labels = { pm02: "PM2.5", rco2: "CO₂", atmp: "", rhum: "" }
  var out = []
  var specs = barMetrics()
  for (var i = 0; i < specs.length; i++) {
    var metric = specs[i]
    var value = metricValue(reading, metric)
    if (value === null) continue
    out.push({
      label: labels[metric],
      value: shortText(reading, metric),
      color: aqiColor(reading, metric, accent)
    })
  }
  return out
}

// 0 = best band, higher = worse.
function exposureRank(reading, metric) {
  var value = metricValue(reading, metric)
  if (value === null) return -1
  var descriptor = metricDescriptor(metric)
  if (descriptor.neutral) return -1
  var bands = descriptor.bands
  for (var i = 0; i < bands.length; i++)
    if (value <= bands[i].upTo) return i
  return bands.length - 1
}

// Color of the worst exposure metric (PM2.5, CO₂, TVOC), for the hero icon.
function overallColor(reading, accent) {
  var color = accent || ""
  var worst = -1
  var metrics = ["pm02", "rco2", "tvocIndex"]
  for (var i = 0; i < metrics.length; i++) {
    var rank = exposureRank(reading, metrics[i])
    if (rank > worst) {
      worst = rank
      color = aqiColor(reading, metrics[i], accent)
    }
  }
  return color
}

// Category label of the worst exposure metric.
function overallCategory(reading) {
  var label = ""
  var worst = -1
  var metrics = ["pm02", "rco2", "tvocIndex"]
  for (var i = 0; i < metrics.length; i++) {
    var rank = exposureRank(reading, metrics[i])
    if (rank > worst) {
      worst = rank
      label = category(reading, metrics[i])
    }
  }
  return label
}

function locationName(reading) {
  return reading ? reading.locationName : ""
}

// Full details line for the panel footer, e.g. "Wifi -46 dBm · I-9PSL".
function deviceText(reading) {
  if (!reading) return ""
  var parts = []
  if (reading.wifi !== null && reading.wifi !== undefined) parts.push("wifi " + reading.wifi + " dBm")
  if (reading.model !== "") parts.push(reading.model)
  if (reading.serialno !== "") parts.push(reading.serialno)
  return parts.join(" · ")
}

if (typeof module !== "undefined") {
  module.exports = {
    parseReading: parseReading,
    metricValue: metricValue,
    formatValue: formatValue,
    valueText: valueText,
    shortText: shortText,
    fullText: fullText,
    metricLabel: metricLabel,
    metricUnit: metricUnit,
    isNeutral: isNeutral,
    category: category,
    aqiColor: aqiColor,
    metricList: metricList,
    barMetrics: barMetrics,
    barSegments: barSegments,
    exposureRank: exposureRank,
    overallColor: overallColor,
    overallCategory: overallCategory,
    locationName: locationName,
    deviceText: deviceText
  }
}