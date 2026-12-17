function batteryPercentage(device) {
  if (!device || !device.isPresent) return -1
  return Math.round(Number(device.percentage || 0) * 100)
}

// Read the battery's own state, not UPower.onBattery: a dock or charger that supplies less than
// the machine draws keeps onBattery false while the battery drains.
function isDischarging(device, dischargingState) {
  return !!(device && device.isPresent && device.state === dischargingState)
}

function shouldWarnLowBattery(device, dischargingState, threshold, alreadyNotified) {
  var level = batteryPercentage(device)
  if (level < 0) return { level: level, notify: false, notifiedLowBattery: !!alreadyNotified }

  var low = isDischarging(device, dischargingState) && level <= threshold
  return {
    level: level,
    notify: low && !alreadyNotified,
    notifiedLowBattery: level <= threshold && !!(alreadyNotified || low)
  }
}

function parseActiveProfile(text) {
  // busctl --json=short prints {"type":"s","data":"balanced"}; an empty or
  // malformed reply (daemon not running) reads as no active profile.
  try {
    return String(JSON.parse(text).data || "").trim()
  } catch (e) {
    return ""
  }
}

function profileAfterRead(current, replyText, signalsAtStart, signalsNow) {
  // A change signal that arrived during the read is newer than its reply.
  return signalsAtStart === signalsNow ? parseActiveProfile(replyText) : current
}

// Re-arm the hardware charge limit after a one-time top-up to 100% once the
// battery finishes charging or external power is unplugged.
function shouldRearmChargeLimit(topUpOnce, device, onBattery, wasOnBattery, fullyChargedState) {
  if (!topUpOnce) return false
  if (wasOnBattery === false && onBattery === true) return true
  if (onBattery || !device || !device.isPresent) return false
  return device.state === fullyChargedState || batteryPercentage(device) >= 100
}

// Usage history for the power panel: one tally per hour the shell saw, keyed
// by the hour's start in epoch seconds (hours of UTC, so a zone offset by half
// an hour sees them run 14:30 to 15:30), holding the seconds the screen was
// on, the seconds on external power, the battery used (every drop between
// records, so a dip that is charged back within the hour still counts), and
// the last battery level.
function parseUsage(text) {
  try {
    var parsed = JSON.parse(text)
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : {}
  } catch (e) {
    return {}
  }
}

function copyHour(hour) {
  var out = {
    screen: hour.screen || 0,
    plugged: hour.plugged || 0,
    used: hour.used || 0
  }
  if (typeof hour.from === "number") out.from = hour.from
  if (typeof hour.level === "number") out.level = hour.level
  return out
}

// Attribute a drop across a suspend to the hours it actually spanned, so the
// wake hour's tooltip shows awake use and asleep hours keep their real drain.
function spreadSleepDrop(hours, held, now, oldest) {
  var drop = held.level - now.level
  if (!(drop > 0) || now.at <= held.at || held.at < oldest) return
  var span = now.at - held.at
  for (var t = held.at; t < now.at; ) {
    var start = t - t % 3600
    var end = Math.min(start + 3600, now.at)
    var hour = hours[start] || { screen: 0, plugged: 0 }
    var copy = copyHour(hour)
    copy.used = (hour.used || 0) + drop * (end - t) / span
    hours[start] = copy
    t = end
  }
}

// `held` is what has been true since the last record and `now` what is true at
// this one: { at, plugged, screenOn, level }, at in epoch seconds.
// Records further apart than maxGap span a suspend: the screen was off for
// it, and it was on external power only if it was at both ends.
function recordUsage(hours, held, now, maxGap) {
  var current = now.at - now.at % 3600
  var oldest = current - 23 * 3600
  var next = {}
  for (var key in hours) if (Number(key) >= oldest && Number(key) <= current) next[key] = copyHour(hours[key])

  var slept = !!(held && now.at - held.at > maxGap)
  var plugged = held && held.plugged && (!slept || now.plugged)
  var screenOn = held && held.screenOn && !slept
  if (plugged || screenOn) {
    var end
    for (var t = Math.max(held.at, oldest); t < now.at; t = end) {
      var start = t - t % 3600
      end = Math.min(start + 3600, now.at)
      var copy = next[start] ? copyHour(next[start]) : { screen: 0, plugged: 0, used: 0 }
      copy.screen += screenOn ? end - t : 0
      copy.plugged += plugged ? end - t : 0
      next[start] = copy
    }
  }

  if (slept) spreadSleepDrop(next, held, now, oldest)

  var last = next[current] ? copyHour(next[current]) : { screen: 0, plugged: 0, used: 0 }
  if (typeof last.from !== "number") last.from = now.level
  // Awake drops stay in the current hour; sleep drops were spread above.
  // A drop since a record older than the window is mostly older drain.
  if (held && !slept && held.at >= oldest)
    last.used = (last.used || 0) + Math.max(0, held.level - now.level)
  last.level = now.level
  next[current] = last
  return next
}

if (typeof module !== "undefined") {
  module.exports = {
    batteryPercentage: batteryPercentage,
    isDischarging: isDischarging,
    shouldWarnLowBattery: shouldWarnLowBattery,
    parseActiveProfile: parseActiveProfile,
    profileAfterRead: profileAfterRead,
    shouldRearmChargeLimit: shouldRearmChargeLimit,
    parseUsage: parseUsage,
    recordUsage: recordUsage
  }
}
