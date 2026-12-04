// Creates and removes synthetic accounts through Rails, for browser journeys.
// SAFETY: refuses to run unless DATABASE_URL names the isolated season_e2e database.
const { execFileSync } = require('child_process')
const path = require('path')

const root = path.resolve(__dirname, '../..')

function assertIsolated() {
  const url = process.env.DATABASE_URL || ''
  if (!url.includes('season_e2e')) {
    throw new Error('Refusing to touch test accounts: DATABASE_URL must name season_e2e.')
  }
}

const SCRIPT = `
  email = ENV.fetch("E2E_EMAIL")
  if ENV["E2E_ACTION"] == "delete"
    User.where(email: email).destroy_all
  else
    u = User.find_or_initialize_by(email: email)
    u.assign_attributes(name: "E2E Person", password: ENV.fetch("E2E_PASSWORD"),
      password_confirmation: ENV.fetch("E2E_PASSWORD"), onboarding_completed: true,
      language: "en", confirmed_at: (ENV["E2E_CONFIRMED"] == "false" ? nil : Time.current))
    u.save!
    u.policy_acceptances.delete_all
    if ENV["E2E_ACCEPTED"] == "true"
      PolicyAcceptanceRecorder.call(user: u, language: "en", source: "policy_gate", policy_version: Legal::Versions.current)
    end
  end
  puts "ok"
`

function run(env) {
  assertIsolated()
  return execFileSync(path.join(root, 'bin/rails'), ['runner', SCRIPT], {
    cwd: root,
    env: { ...process.env, ...env },
    encoding: 'utf8',
  })
}

// An account that has never accepted the current policy (gate applies).
function createGatedUser(email, password) {
  run({ E2E_EMAIL: email, E2E_PASSWORD: password, E2E_ACCEPTED: 'false' })
}
// An account that has accepted the current policy (reaches the calendar).
function createAcceptedUser(email, password) {
  run({ E2E_EMAIL: email, E2E_PASSWORD: password, E2E_ACCEPTED: 'true' })
}
// An account whose email has not been confirmed yet.
function createUnconfirmedUser(email, password) {
  run({ E2E_EMAIL: email, E2E_PASSWORD: password, E2E_ACCEPTED: 'true', E2E_CONFIRMED: 'false' })
}
function deleteUser(email) {
  run({ E2E_EMAIL: email, E2E_ACTION: 'delete' })
}

module.exports = { createGatedUser, createAcceptedUser, createUnconfirmedUser, deleteUser }
