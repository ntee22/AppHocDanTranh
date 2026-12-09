export const MAX_DEVICES = 3;

/** Each purchase may be used on a few devices; a device already known is always allowed. */
export function registerDevice(known: string[], deviceId: string, max = MAX_DEVICES) {
  if (!deviceId) return { allowed: false, devices: known };
  if (known.includes(deviceId)) return { allowed: true, devices: known };
  if (known.length >= max) return { allowed: false, devices: known };
  return { allowed: true, devices: [...known, deviceId] };
}
