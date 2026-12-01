enum AiProvider {
  claude(
    'Claude',
    'console.anthropic.com',
    'api.anthropic.com',
    'claude-opus-5-5',
    'claude-sonnet-5-5',
    'docs.claude.com/en/docs/about-claude/models',
  ),
  openai(
    'OpenAI',
    'platform.openai.com',
    'api.openai.com',
    'gpt-5',
    'gpt-5-mini',
    'platform.openai.com/docs/models',
  );

  const AiProvider(
    this.label,
    this.keyHost,
    this.host,
    this.defaultModel,
    this.defaultFastModel,
    this.modelsUrl,
  );

  final String label;
  final String keyHost;
  final String host;
  final String defaultModel;
  final String defaultFastModel;
  final String modelsUrl;
}
