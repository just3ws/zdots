# frozen_string_literal: true

module Zdots
  module AI
    class LocalityError < StandardError; end

    def self.client
      assert_local!
      @client ||= build_client
    end

    def self.reset!
      @client = nil
    end

    def self.endpoint
      Zdots::Config.ai_endpoint
    end

    def self.embed_endpoint
      Zdots::Config.embed_endpoint
    end

    def self.embed_client
      assert_local!
      @embed_client ||= EmbedConnection.new
    end

    def self.assert_local!
      mode = ENV.fetch("ZDOTS_AI_MODE", "local")
      if mode == "none"
        audit_log("ai_gate_triggered", "tool=zdots mode=none")
        raise LocalityError, "AI unavailable (ZDOTS_AI_MODE=none)"
      end
      return if mode == "cloud"

      unless local_endpoint?(endpoint)
        audit_log("endpoint_assertion_fail", "endpoint=#{endpoint} mode=#{mode}")
        raise LocalityError, "SECURITY: AI endpoint is not local: #{endpoint}"
      end
      audit_log("endpoint_assertion_pass", "endpoint=#{endpoint} mode=#{mode}")
    end

    class << self
      private

      def reset_clients!
        @client = nil
        @embed_client = nil
      end

      def build_client
        require "ruby_llm"
        ep = endpoint
        RubyLLM.configure do |c|
          c.openai_api_key         = "local"
          c.openai_api_base        = "#{ep}/v1"
          c.openai_use_system_role = true
          c.openai_protocol        = :chat_completions if c.respond_to?(:openai_protocol=)
          c.default_model          = "local"
          # 90s bombed long distills (transcription/docs_sync) with Net::ReadTimeout —
          # local llama legitimately chews minutes on multi-thousand-token prompts.
          c.request_timeout        = 300
        end
        Connection.new
      end

      def local_endpoint?(url)
        require "uri"
        host = URI.parse(url).host.to_s
        host == "localhost" ||
          host == "::1" ||
          host.match?(/\A127\./) ||
          host.match?(/\A10\./) ||
          host.match?(/\A172\.(1[6-9]|2[0-9]|3[01])\./) ||
          host.match?(/\A192\.168\./)
      rescue URI::InvalidURIError
        false
      end

      def audit_log(event, detail = "")
        return unless RbConfig::CONFIG["host_os"].include?("darwin")

        type = case event
               when /_fail|_triggered|_violation/ then "fault"
               when /_pass|_redacted/             then "info"
               else "default"
               end
        system(
          "/usr/bin/log", "emit",
          "--subsystem", "com.zdots",
          "--category",  "phi-boundary",
          "--type",      type,
          "--public",
          "event=#{event} #{detail}",
          exception: false
        )
      end
    end

    # Direct HTTP adapter for the embedding server (port 11501).
    # Bypasses RubyLLM global config — the embed server is a separate process.
    class EmbedConnection
      require "net/http"
      require "json"

      EmbedResult = Struct.new(:vectors, :embedding)

      def embed(model:, input:)
        ep  = Zdots::AI.embed_endpoint
        uri = URI("#{ep}/v1/embeddings")
        http = Net::HTTP.new(uri.host, uri.port)
        http.read_timeout = 60

        req = Net::HTTP::Post.new(uri.path, "Content-Type" => "application/json")
        req.body = JSON.generate({ model: model, input: input })

        res = http.request(req)
        raise "Embed server returned #{res.code}: #{res.body[0, 200]}" unless res.code.to_i == 200

        vector = JSON.parse(res.body).dig("data", 0, "embedding")
        raise "Empty embedding in response" if vector.nil? || vector.empty?

        EmbedResult.new(vector, vector)
      end
    end

    # Thin adapter over the RubyLLM module-level API.
    class Connection
      CALL_OPTS = { provider: "openai", assume_model_exists: true }.freeze

      def chat(model:, messages:, temperature:)
        c = RubyLLM.chat(**CALL_OPTS, model: model)
        c.with_temperature(temperature) if temperature
        sys  = messages.find { |m| m[:role] == "system" }
        user = messages.find { |m| m[:role] == "user" }
        c.with_instructions(sys[:content]) if sys
        c.ask(user[:content])
      end

      def embed(model:, input:)
        RubyLLM.embed(input, **CALL_OPTS, model: model)
      end
    end
  end
end
