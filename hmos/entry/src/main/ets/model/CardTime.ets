import { uiText } from './UiStrings';

export class CardTimeLabel {
  text: string = '';
  absolute: string = '';
  refreshAt: number = 0;
}

const minute: number = 60000;
const hour: number = 60 * minute;

// Calendar days, not fixed 24-hour windows. In particular, yesterday can be
// shorter or longer than 24 hours when the time-zone offset changes.
export function cardTimeLabel(created: number, now: number, locale: string, full: boolean): CardTimeLabel {
  const result = new CardTimeLabel();
  const instant = new Date(created);
  result.absolute = new Intl.DateTimeFormat(locale, {
    year: 'numeric', month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit'
  }).format(instant);
  if (full) {
    result.text = result.absolute;
    return result;
  }

  const age = now - created;
  const day = new Date(now);
  const today = new Date(day.getFullYear(), day.getMonth(), day.getDate()).getTime();
  const yesterday = new Date(day.getFullYear(), day.getMonth(), day.getDate() - 1).getTime();
  const tomorrow = new Date(day.getFullYear(), day.getMonth(), day.getDate() + 1).getTime();
  if (age < 0 || created < yesterday) {
    // Imported data can be ahead of the device clock. Do not claim it just happened.
    result.text = new Intl.DateTimeFormat(locale, { year: 'numeric', month: 'short', day: 'numeric' }).format(instant);
    if (age < 0) { result.refreshAt = Math.min(created, tomorrow); }
  } else if (created < today) {
    result.text = uiText('昨天', locale);
    result.refreshAt = tomorrow;
  } else if (age < minute) {
    result.text = uiText('刚刚', locale);
    result.refreshAt = Math.min(created + minute, tomorrow);
  } else {
    const interval = age < hour ? minute : hour;
    const units = Math.floor(age / interval);
    result.text = new Intl.RelativeTimeFormat(locale).format(-units, interval === minute ? 'minute' : 'hour');
    result.refreshAt = Math.min(created + (units + 1) * interval, tomorrow);
  }
  return result;
}
