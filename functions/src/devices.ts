export const MAX_DEVICES = 3;
/** How often a purchase may move to a new device once all its places are taken. */
export const SWAP_EVERY_MS = 30 * 24 * 60 * 60 * 1000;

/** The devices one purchase is used on, when each was last seen, and when one last replaced another. */
export interface DeviceList {
  devices: string[];
  seen: Record<string, number>;
  swappedAt?: number;
}

/**
 * Each purchase may be used on a few devices; a device already known is always allowed. When
 * all places are taken, a new device (a new phone, or an iPhone that lost its id) takes the
 * place of the one unused longest, at most once every 30 days, so nobody needs support to
 * change phones but a purchase cannot be passed around.
 */
export function registerDevice(list: DeviceList, deviceId: string, now: number, max = MAX_DEVICES) {
  if (!deviceId) return { allowed: false, list };
  const seen = { ...list.seen, [deviceId]: now };
  if (list.devices.includes(deviceId)) return { allowed: true, list: { ...list, seen } };
  if (list.devices.length < max) return { allowed: true, list: { ...list, devices: [...list.devices, deviceId], seen } };
  if (list.swappedAt !== undefined && now - list.swappedAt < SWAP_EVERY_MS) return { allowed: false, list };

  // Devices saved before dates were kept count as the oldest; ties go to the first added.
  const lastSeen = (id: string) => list.seen[id] ?? 0;
  const oldest = list.devices.reduce((a, b) => (lastSeen(b) < lastSeen(a) ? b : a));
  delete seen[oldest];
  return { allowed: true, list: { devices: [...list.devices.filter((d) => d !== oldest), deviceId], seen, swappedAt: now } };
}
