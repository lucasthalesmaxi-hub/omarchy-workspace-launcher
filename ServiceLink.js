.pragma library

// Shared pointer to the plugin's Service.qml instance.
//
// A `.pragma library` script has one instance per QML engine, so the service
// and every monitor's bar widget meet here regardless of load order. This also
// lets widgets find the service when the bar facade gives them no shell, or
// when the service loads after the widget; a reloaded service replaces the
// previous registration without the old instance wiping the new one.

var service = null
var listeners = []
var actionListeners = []

function current() {
  return service
}

function register(next) {
  service = next
  notify()
}

function unregister(old) {
  if (service !== old) return
  service = null
  notify()
}

function subscribe(listener) {
  if (typeof listener !== "function") return
  if (listeners.indexOf(listener) === -1) listeners.push(listener)
}

function unsubscribe(listener) {
  var i = listeners.indexOf(listener)
  if (i !== -1) listeners.splice(i, 1)
}

function notify() {
  var snapshot = listeners.slice()
  for (var i = 0; i < snapshot.length; i++) {
    try {
      snapshot[i](service)
    } catch (e) {}
  }
}

function subscribeActions(listener) {
  if (typeof listener === "function" && actionListeners.indexOf(listener) === -1)
    actionListeners.push(listener)
}

function unsubscribeActions(listener) {
  var index = actionListeners.indexOf(listener)
  if (index !== -1) actionListeners.splice(index, 1)
}

function notifyAction(action, payload) {
  var snapshot = actionListeners.slice()
  for (var index = 0; index < snapshot.length; index++) {
    try { snapshot[index](String(action || ""), payload || ({})) } catch (e) {}
  }
}
