import { blockingReason } from './core.mjs';

// Proposed defaults only. No keyboard/gamepad APIs or engine bindings are installed here.
export const DEFAULT_BINDINGS = Object.freeze({
  keyboardActivate: 'KeyP',
  keyboardCancel: 'Escape',
  controllerModifier: 'leftShoulder',
  controllerActivate: 'rightStickPress',
  controllerCancel: null,
});

const BUTTONS = new Set(['leftShoulder', 'rightShoulder', 'leftTrigger', 'rightTrigger',
  'leftStickPress', 'rightStickPress', 'faceNorth', 'faceSouth', 'faceEast', 'faceWest',
  'dpadUp', 'dpadDown', 'dpadLeft', 'dpadRight', 'start', 'select']);
const KEY = /^(Key[A-Z]|Digit[0-9]|F(?:[1-9]|1[0-2])|Escape|Space|Enter|Tab|Backquote|Arrow(?:Up|Down|Left|Right))$/;

export function validateBindings(overrides = {}) {
  if (!overrides || typeof overrides !== 'object' || Array.isArray(overrides)) {
    throw new TypeError('Bindings must be an object');
  }
  for (const name of Object.keys(overrides)) {
    if (!Object.hasOwn(DEFAULT_BINDINGS, name)) throw new TypeError(`Unknown binding: ${name}`);
  }
  const bindings = { ...DEFAULT_BINDINGS, ...overrides };
  for (const name of ['keyboardActivate', 'keyboardCancel']) {
    if (typeof bindings[name] !== 'string' || !KEY.test(bindings[name])) {
      throw new TypeError(`${name} must be a supported physical key code`);
    }
  }
  for (const name of ['controllerModifier', 'controllerActivate', 'controllerCancel']) {
    if (name === 'controllerCancel' && bindings[name] === null) continue;
    if (!BUTTONS.has(bindings[name])) throw new TypeError(`${name} must be a logical controller button`);
  }
  if (bindings.keyboardActivate === bindings.keyboardCancel ||
      bindings.controllerModifier === bindings.controllerActivate ||
      (bindings.controllerCancel !== null && [bindings.controllerModifier, bindings.controllerActivate].includes(bindings.controllerCancel))) {
    throw new TypeError('Activation, modifier and cancellation bindings must be distinct');
  }
  return Object.freeze(bindings);
}

function buttons(values, allowed) {
  if (!Array.isArray(values) || values.length > 64 ||
      !values.every(value => typeof value === 'string' && allowed(value))) return null;
  return new Set(values);
}

export class InputMapper {
  constructor(consumeBindings, overrides = {}) {
    this.bindings = validateBindings(overrides);
    this._consume = consumeBindings;
    this._previousKeys = new Set();
    this._previousButtons = new Set();
    this._keyboardArmed = false;
    this._controllerArmed = false;
    this._reason = 'release_before_activation';
  }

  status() { return Object.freeze({ reason: this._reason }); }

  update(raw, context) {
    const result = { activate: false, cancel: false };
    const b = this.bindings;
    const keys = raw?.keyboard?.available === true
      ? buttons(raw.keyboard.down, key => KEY.test(key)) : null;
    const pad = raw?.controller?.connected === true
      ? buttons(raw.controller.down, button => BUTTONS.has(button)) : null;
    const safe = context?.enabled === true && blockingReason(context.world) === null;
    const keyboardEnabled = safe && keys !== null && context.keyboardSupported === true &&
      context.keyboardCanConsume === true;
    const controllerEnabled = safe && pad !== null && context.controllerSupported === true &&
      context.controllerCanConsume === true;
    const candidates = [];
    this._reason = safe ? 'no_fresh_press' : 'unsupported_or_unsafe_context';

    if (!keyboardEnabled) this._keyboardArmed = false;
    else {
      if (!keys.has(b.keyboardActivate) && !keys.has(b.keyboardCancel)) this._keyboardArmed = true;
      if (this._keyboardArmed) {
        if (keys.has(b.keyboardCancel) && !this._previousKeys.has(b.keyboardCancel)) {
          candidates.push({ source: 'keyboard', kind: 'cancel', controls: [b.keyboardCancel] });
        }
        if (keys.has(b.keyboardActivate) && !this._previousKeys.has(b.keyboardActivate)) {
          candidates.push({ source: 'keyboard', kind: 'activate', controls: [b.keyboardActivate] });
        }
      }
    }
    if (!controllerEnabled) this._controllerArmed = false;
    else {
      if (!pad.has(b.controllerActivate) && (b.controllerCancel === null || !pad.has(b.controllerCancel))) {
        this._controllerArmed = true;
      }
      if (this._controllerArmed) {
        if (b.controllerCancel !== null && pad.has(b.controllerCancel) && !this._previousButtons.has(b.controllerCancel)) {
          candidates.push({ source: 'controller', kind: 'cancel', controls: [b.controllerCancel] });
        }
        // Modifier must already be held before a fresh stick/button click.
        if (pad.has(b.controllerModifier) && this._previousButtons.has(b.controllerModifier) &&
            pad.has(b.controllerActivate) && !this._previousButtons.has(b.controllerActivate)) {
          candidates.push({ source: 'controller', kind: 'activate',
            controls: [b.controllerModifier, b.controllerActivate] });
        }
      }
    }
    this._previousKeys = keys ?? new Set();
    this._previousButtons = pad ?? new Set();

    // A cancel candidate wins over activation from either source.
    const cancelling = candidates.some(candidate => candidate.kind === 'cancel');
    for (const candidate of candidates.filter(candidate => !cancelling || candidate.kind === 'cancel')) {
      let consumed = false;
      try {
        consumed = typeof this._consume === 'function' && this._consume(Object.freeze({
          ...candidate, controls: Object.freeze(candidate.controls),
        })) === true;
      } catch { /* Failed/uncertain consumption cannot activate the mod. */ }
      if (!consumed) {
        this._reason = 'input_not_safely_consumed';
        if (candidate.source === 'keyboard') this._keyboardArmed = false;
        else this._controllerArmed = false;
        continue;
      }
      result[candidate.kind] = true;
      this._reason = `${candidate.source}_${candidate.kind}`;
      break;
    }
    return Object.freeze(result);
  }
}
