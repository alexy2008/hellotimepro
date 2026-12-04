const { useAuth } = require("../stores/auth");
let pending;
function offer(capsule) {
  pending = { capsule, epoch: useAuth.getState().epoch, at: Date.now() };
}
function receive(code) {
  const entry = pending;
  pending = null;
  if (entry && entry.capsule.code === code && entry.epoch === useAuth.getState().epoch && Date.now() - entry.at < 10000)
    return entry.capsule;
  return null;
}
module.exports = { offer, receive };
