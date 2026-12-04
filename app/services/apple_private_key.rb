# Normalises and validates the Sign in with Apple private key read from the
# APPLE_PRIVATE_KEY environment variable.
#
# Env-var pastes commonly arrive in shapes that OpenSSL rejects with
# "invalid curve name": wrapped in literal quotes (as shown in .env.template),
# with newlines escaped as \n, with CRLF endings, or with the newlines flattened
# to spaces. This class converts every supported shape back to a canonical PEM.
#
# It never raises on bad input and never returns or logs key material from
# validation errors.
class ApplePrivateKey
  PEM_PATTERN = /-----BEGIN ([A-Z0-9 ]+)-----\s*(.*?)\s*-----END \1-----/m
  PEM_LINE_WIDTH = 64

  def self.normalize(raw)
    return nil if raw.nil?

    value = raw.to_s.strip
    return nil if value.empty?

    value = unquote(value)
    value = value.gsub("\\n", "\n").gsub("\r\n", "\n").strip

    match = value.match(PEM_PATTERN)
    return value unless match

    label = match[1]
    body = match[2].gsub(/\s+/, "")
    lines = body.scan(/.{1,#{PEM_LINE_WIDTH}}/o)
    "-----BEGIN #{label}-----\n#{lines.join("\n")}\n-----END #{label}-----\n"
  end

  def self.valid?(raw)
    key = normalize(raw)
    return false if key.nil?

    OpenSSL::PKey::EC.new(key).private?
  rescue OpenSSL::PKey::PKeyError, ArgumentError, TypeError
    false
  end

  # Returns nil when the configured value is absent or usable, otherwise a
  # safe, key-free description of the problem for boot-time logging.
  def self.configuration_error(raw)
    return nil if raw.nil? || raw.to_s.strip.empty?
    return nil if valid?(raw)

    "APPLE_PRIVATE_KEY is set but could not be parsed as an EC private key. " \
      "Expected a PEM block (BEGIN/END PRIVATE KEY); check for stray quotes or line-break changes."
  end

  def self.unquote(value)
    return value if value.length < 2

    first = value[0]
    last = value[-1]
    (first == last && ['"', "'"].include?(first)) ? value[1..-2].strip : value
  end
  private_class_method :unquote
end
