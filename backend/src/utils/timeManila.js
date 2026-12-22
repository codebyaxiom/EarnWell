const MANILA_OFFSET_MS = 8 * 60 * 60 * 1000;

/**
 * Formats a Date (default: now) as an explicit Asia/Manila ISO-8601 string
 * anchored to `+08:00` (`YYYY-MM-DDTHH:mm:ss.mmm+08:00`).
 */
function nowManilaIso(date = new Date()) {
  const manila = new Date(date.getTime() + MANILA_OFFSET_MS);
  const year = String(manila.getUTCFullYear()).padStart(4, '0');
  const month = String(manila.getUTCMonth() + 1).padStart(2, '0');
  const day = String(manila.getUTCDate()).padStart(2, '0');
  const hour = String(manila.getUTCHours()).padStart(2, '0');
  const minute = String(manila.getUTCMinutes()).padStart(2, '0');
  const second = String(manila.getUTCSeconds()).padStart(2, '0');
  const milli = String(manila.getUTCMilliseconds()).padStart(3, '0');
  return `${year}-${month}-${day}T${hour}:${minute}:${second}.${milli}+08:00`;
}

module.exports = { nowManilaIso };
