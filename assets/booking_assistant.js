(() => {
  if (window.NeuBookingAssistant) return;
  let status = {state: 'idle'}, selected = null, validating = false, submitted = false, token = '', snapshot = null, selectedSlot = null;
  function emit(state) {
    status = {state, token, slot: selectedSlot, court: selected === null ? null : deviceList[selected].name};
    if (window.BookingAssistant) window.BookingAssistant.postMessage(JSON.stringify(status));
    return status;
  }
  function trusted() {
    return location.hostname === 'book.neu.edu.cn' &&
      location.pathname.replace(/;jsessionid=[A-Za-z0-9._-]+$/, '') === '/booking/page/rule/stadium/ypg_ymb' &&
      Array.isArray(window.deviceList) && typeof window.today === 'string' &&
      typeof window.showWarn === 'function' && typeof window.submitOrder === 'function' &&
      window.$ && typeof $.ajax === 'function';
  }
  function times(name) {
    return (name.match(/\d{1,2}:\d{2}/g) || []).map(t => t.padStart(5, '0')).join('-');
  }
  window.NeuBookingAssistant = {
    status: () => status,
    prepare(plan) {
      token = plan.token || '';
      if (!trusted()) return emit('unsupported');
      if (validating || submitted) return status;
      if (!Array.isArray(plan.companions) || plan.companions.length < 1 || plan.companions.length > 5 ||
          plan.companions.some(p => typeof p.name !== 'string' || !p.name.trim() || p.name.length > 40 ||
            typeof p.no !== 'string' || !/^[0-9A-Za-z_-]{1,32}$/.test(p.no))) return emit('invalid');
      if (today !== plan.date) return emit('wrongDate');
      const slots = plan.slots === undefined ? [{start:plan.start,end:plan.end}] : plan.slots;
      const validTime = t => typeof t === 'string' && /^(?:[01]\d|2[0-3]):[0-5]\d$/.test(t);
      if (!Array.isArray(slots) || slots.length < 1 || slots.length > 10 ||
          slots.some(s => !s || !validTime(s.start) || !validTime(s.end) || s.start >= s.end) ||
          new Set(slots.map(s => s.start+'-'+s.end)).size !== slots.length ||
          !Array.isArray(plan.courts) || plan.courts.length < 1 || plan.courts.length > 12 ||
          plan.courts.some(c => !Number.isInteger(c) || c<1 || c>12) || new Set(plan.courts).size !== plan.courts.length) return emit('invalid');
      selected = null; selectedSlot = null;
      let period = null;
      choosePeriod: for (const slot of slots) {
        for (const court of plan.courts) {
          const index = deviceList.findIndex(d => d.name === court + '号羽毛球场');
          if (index < 0) continue;
          const d = deviceList[index];
          if (!Array.isArray(d.periodList) || d.userCount !== 6) return emit('unsupported');
          const matches = d.periodList.filter(p => typeof p.name === 'string' && times(p.name) === slot.start + '-' + slot.end);
          if (matches.length > 1) return emit('unsupported');
          if (matches.length === 1) {
            selected = index; period = matches[0]; selectedSlot = slot.start+'–'+slot.end;
            break choosePeriod;
          }
        }
      }
      if (selected === null) return emit('unavailable');
      const trigger = document.getElementById('trigger' + selected);
      const fields = Array.from({length:5}, (_, i) => ['name', 'no'].map(k => document.getElementById(k + selected + i)));
      if (!trigger || fields.some(pair => pair.some(x => !x))) return emit('unsupported');
      fields.forEach((pair,i) => pair.forEach((input,j) => {
        input.value = plan.companions[i]?.[j === 0 ? 'name' : 'no'] || '';
        input.dispatchEvent(new Event('input', {bubbles:true}));
        input.dispatchEvent(new Event('change', {bubbles:true}));
      }));
      trigger.textContent = typeof takeOffMark === 'function' ? takeOffMark(period.name) : period.name;
      if (typeof openBook === 'function' && document.getElementById(String(selected))?.textContent === '展开预约') openBook(selected);
      snapshot = {date: today, trigger:trigger.textContent, values:fields.map(pair=>pair.map(input=>input.value))};
      validating = true;
      const original = $.ajax;
      $.ajax = function(options) {
        const path = String(options.url || '').split('?')[0];
        const kind = path === '/booking/order/stadium/createPEValidate' ? 'validate' : path === '/booking/order/stadium/createPE' ? 'create' : null;
        if (!kind) return original.apply(this, arguments);
        const success = options.success, error = options.error;
        const wrapped = {...options,
          success(result) {
            emit(result?.code === 0 ? (kind === 'validate' ? 'validated' : result.data ? 'created' : 'unknown') : 'rejected');
            if (success) return success.apply(this, arguments);
          },
          error() { emit('unknown'); if (error) return error.apply(this, arguments); }
        };
        return original.call(this, wrapped);
      };
      emit('validating');
      try { showWarn(selected); } catch (_) { emit('unknown'); }
      return status;
    },
    submit() {
      if (!trusted() || status.state !== 'validated' || submitted || selected === null) return status;
      if (today !== snapshot.date || document.getElementById('trigger'+selected)?.textContent !== snapshot.trigger ||
          snapshot.values.some((pair,i)=>pair.some((value,j)=>document.getElementById((j===0?'name':'no')+selected+i)?.value !== value))) return emit('invalid');
      submitted = true;
      emit('submitting');
      try { submitOrder(selected); } catch (_) { emit('unknown'); }
      return status;
    }
  };
})()
