enum AiProvider {
  claude('Claude', 'console.anthropic.com', 'claude-opus-5-5'),
  openai('OpenAI', 'platform.openai.com', 'gpt-5');

  const AiProvider(this.label, this.keyHost, this.defaultModel);

  final String label;
  final String keyHost;
  final String defaultModel;
}
