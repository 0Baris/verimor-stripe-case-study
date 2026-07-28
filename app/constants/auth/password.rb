module Auth
  module Password
    MIN_LENGTH = 8
    UPPERCASE_PATTERN = /\p{Lu}/u
    DIGIT_PATTERN = /\p{Nd}/u
    SPECIAL_PATTERN = /[^\p{L}\p{N}\s]/u

    def self.valid?(value)
      password = value.to_s
      password.length >= MIN_LENGTH &&
        password.match?(UPPERCASE_PATTERN) &&
        password.match?(DIGIT_PATTERN) &&
        password.match?(SPECIAL_PATTERN)
    end
  end
end
