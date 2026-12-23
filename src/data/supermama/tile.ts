// ToolsHub tile copy (sync, tiny). Full screen copy is loaded per language from ./<lang>.json.
const DESCRIPTIONS: Record<string, string> = {
  az: 'Analar üçün studiya: məşğələlər, video kurslar və mütəxəssislər',
  ru: 'Студия для мам: занятия, видеокурсы и специалисты',
  en: 'A studio for mums: classes, video courses and experts',
};

export function supermamaTileText(language: string): { name: string; description: string } {
  return { name: 'Supermama', description: DESCRIPTIONS[language] ?? DESCRIPTIONS.en };
}
