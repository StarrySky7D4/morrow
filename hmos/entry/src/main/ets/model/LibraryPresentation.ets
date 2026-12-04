export interface LibraryPresentation {
  backup: string;
  recovery: string;
  chooseLibrary: string;
  hideLibraries: string;
  switchPrevious: string;
  activeStatus: string;
  importWindows: string;
  restoreKey: string;
  snapshotContents: string;
  keyContents: string;
  restoreSnapshot: string;
  windowsContents: string;
  restoreKeyGuide: string;
}

// These details describe the HarmonyOS backup and key binding. The shared
// Flutter catalog supplies the labels for actions common to both platforms.
const copy: Record<string, LibraryPresentation> = {
  'zh': {
    backup: '备份', recovery: '恢复与迁移', chooseLibrary: '选择资料库', hideLibraries: '收起资料库列表',
    switchPrevious: '切换到上一个资料库', activeStatus: '已启用审计封存，系统密钥保护签名身份。',
    importWindows: '导入 Windows 备份', restoreKey: '恢复保护文件',
    snapshotContents: '保存卡片、草稿、附件、已确认的工作台外观和审计记录。恢复时需要原系统密钥。',
    keyContents: '单独保存保护文件，用于配合原资料库恢复签名身份。',
    restoreSnapshot: '将鸿蒙内容库备份恢复到独立资料库。恢复时需要原系统密钥。',
    windowsContents: '将 Windows 备份中的卡片、草稿和附件导入新资料库。',
    restoreKeyGuide: '选择与原资料库配对的 .backup 文件。恢复时需要原系统密钥。'
  },
  'en': {
    backup: 'Back up', recovery: 'Restore or import', chooseLibrary: 'Choose library', hideLibraries: 'Hide libraries',
    switchPrevious: 'Switch to previous library', activeStatus: 'Audit sealing is active. The system protects the signing identity.',
    importWindows: 'Import Windows backup', restoreKey: 'Restore protection file',
    snapshotContents: 'Save cards, drafts, attachments, confirmed workbench appearance and audit records. Restoring the backup requires the original system key.',
    keyContents: 'Save the protection file separately to recover the signing identity for the original library.',
    restoreSnapshot: 'Restore a HarmonyOS backup as a separate library. This requires the original system key.',
    windowsContents: 'Import cards, drafts and attachments from a Windows backup into a new library.',
    restoreKeyGuide: 'Choose the .backup file for the original library. Restoring it requires the original system key.'
  },
  'ja': {
    backup: 'バックアップ', recovery: '復元とインポート', chooseLibrary: 'ライブラリを選択', hideLibraries: 'ライブラリ一覧を閉じる',
    switchPrevious: '前のライブラリに切り替え', activeStatus: '監査記録の封印は有効です。システムキーで署名 ID を保護しています。',
    importWindows: 'Windows のバックアップをインポート', restoreKey: '保護ファイルを復元',
    snapshotContents: 'カード、下書き、添付ファイル、確定した外観設定、監査記録を保存します。復元には元のシステムキーが必要です。',
    keyContents: '元のライブラリの署名 ID を復元できるように、保護ファイルを個別に保存します。',
    restoreSnapshot: 'HarmonyOS のバックアップを別のライブラリとして復元します。元のシステムキーが必要です。',
    windowsContents: 'Windows のバックアップに含まれるカード、下書き、添付ファイルを新しいライブラリにインポートします。',
    restoreKeyGuide: '元のライブラリに対応する .backup ファイルを選択してください。復元には元のシステムキーが必要です。'
  },
  'ko': {
    backup: '백업', recovery: '복원 및 가져오기', chooseLibrary: '라이브러리 선택', hideLibraries: '라이브러리 목록 닫기',
    switchPrevious: '이전 라이브러리로 전환', activeStatus: '감사 기록 봉인이 활성화되었습니다. 시스템 키가 서명 ID를 보호합니다.',
    importWindows: 'Windows 백업 가져오기', restoreKey: '보호 파일 복원',
    snapshotContents: '카드, 초안, 첨부 파일, 확인된 작업 공간 모양 및 감사 기록을 저장합니다. 복원하려면 원래 시스템 키가 필요합니다.',
    keyContents: '원래 라이브러리의 서명 ID를 복원할 수 있도록 보호 파일을 별도로 저장합니다.',
    restoreSnapshot: 'HarmonyOS 백업을 별도의 라이브러리로 복원합니다. 원래 시스템 키가 필요합니다.',
    windowsContents: 'Windows 백업의 카드, 초안, 첨부 파일을 새 라이브러리로 가져옵니다.',
    restoreKeyGuide: '원래 라이브러리에 해당하는 .backup 파일을 선택하세요. 복원하려면 원래 시스템 키가 필요합니다.'
  },
  'de': {
    backup: 'Sicherung', recovery: 'Wiederherstellen oder importieren', chooseLibrary: 'Bibliothek auswählen',
    hideLibraries: 'Bibliotheksliste schließen', importWindows: 'Windows-Sicherung importieren', restoreKey: 'Schutzdatei wiederherstellen',
    switchPrevious: 'Zur vorherigen Bibliothek wechseln',
    activeStatus: 'Das Prüfprotokoll wird versiegelt. Der Systemschlüssel schützt die Signaturidentität.',
    snapshotContents: 'Sichert Karten, Entwürfe, Anhänge, bestätigte Darstellungseinstellungen und Prüfprotokolle. Zur Wiederherstellung ist der ursprüngliche Systemschlüssel erforderlich.',
    keyContents: 'Speichert die Schutzdatei separat, um die Signaturidentität der ursprünglichen Bibliothek wiederherzustellen.',
    restoreSnapshot: 'Stellt eine HarmonyOS-Sicherung als eigene Bibliothek wieder her. Dazu ist der ursprüngliche Systemschlüssel erforderlich.',
    windowsContents: 'Importiert Karten, Entwürfe und Anhänge aus einer Windows-Sicherung in eine neue Bibliothek.',
    restoreKeyGuide: 'Wählen Sie die .backup-Datei der ursprünglichen Bibliothek. Zur Wiederherstellung ist der ursprüngliche Systemschlüssel erforderlich.'
  },
  'fr': {
    backup: 'Sauvegarde', recovery: 'Restauration et importation', chooseLibrary: 'Choisir une bibliothèque',
    hideLibraries: 'Fermer la liste des bibliothèques', importWindows: 'Importer une sauvegarde Windows',
    restoreKey: 'Restaurer le fichier de protection',
    switchPrevious: 'Revenir à la bibliothèque précédente',
    activeStatus: 'Le scellement du journal d’audit est actif. La clé système protège l’identité de signature.',
    snapshotContents: 'Enregistre les cartes, les brouillons, les pièces jointes, l’apparence confirmée et le journal d’audit. La restauration exige la clé système d’origine.',
    keyContents: 'Enregistre séparément le fichier de protection pour rétablir l’identité de signature de la bibliothèque d’origine.',
    restoreSnapshot: 'Restaure une sauvegarde HarmonyOS dans une bibliothèque distincte. La clé système d’origine est nécessaire.',
    windowsContents: 'Importe les cartes, les brouillons et les pièces jointes d’une sauvegarde Windows dans une nouvelle bibliothèque.',
    restoreKeyGuide: 'Choisissez le fichier .backup associé à la bibliothèque d’origine. La restauration exige la clé système d’origine.'
  },
  'es': {
    backup: 'Copia de seguridad', recovery: 'Restaurar o importar', chooseLibrary: 'Elegir biblioteca',
    hideLibraries: 'Cerrar la lista de bibliotecas', importWindows: 'Importar una copia de Windows', restoreKey: 'Restaurar archivo de protección',
    switchPrevious: 'Cambiar a la biblioteca anterior',
    activeStatus: 'El sellado de los registros de auditoría está activo. La clave del sistema protege la identidad de firma.',
    snapshotContents: 'Guarda las tarjetas, los borradores, los archivos adjuntos, la apariencia confirmada y los registros de auditoría. Para restaurarlos se necesita la clave del sistema original.',
    keyContents: 'Guarda por separado el archivo de protección para recuperar la identidad de firma de la biblioteca original.',
    restoreSnapshot: 'Restaura una copia de HarmonyOS como biblioteca independiente. Se necesita la clave del sistema original.',
    windowsContents: 'Importa tarjetas, borradores y archivos adjuntos de una copia de Windows a una biblioteca nueva.',
    restoreKeyGuide: 'Elija el archivo .backup de la biblioteca original. Para restaurarlo se necesita la clave del sistema original.'
  },
  'pt': {
    backup: 'Cópia de segurança', recovery: 'Restaurar ou importar', chooseLibrary: 'Escolher biblioteca',
    hideLibraries: 'Fechar lista de bibliotecas', importWindows: 'Importar cópia do Windows', restoreKey: 'Restaurar arquivo de proteção',
    switchPrevious: 'Alternar para a biblioteca anterior',
    activeStatus: 'O selamento dos registros de auditoria está ativo. A chave de sistema protege a identidade de assinatura.',
    snapshotContents: 'Salva cartões, rascunhos, anexos, a aparência confirmada e os registros de auditoria. A restauração requer a chave de sistema original.',
    keyContents: 'Salva o arquivo de proteção separadamente para recuperar a identidade de assinatura da biblioteca original.',
    restoreSnapshot: 'Restaura uma cópia do HarmonyOS como uma biblioteca separada. A chave de sistema original é necessária.',
    windowsContents: 'Importa cartões, rascunhos e anexos de uma cópia do Windows para uma nova biblioteca.',
    restoreKeyGuide: 'Escolha o arquivo .backup da biblioteca original. A restauração requer a chave de sistema original.'
  },
  'ru': {
    backup: 'Резервное копирование', recovery: 'Восстановление и импорт', chooseLibrary: 'Выбрать библиотеку',
    hideLibraries: 'Закрыть список библиотек', importWindows: 'Импортировать копию Windows', restoreKey: 'Восстановить файл защиты',
    switchPrevious: 'Переключиться на предыдущую библиотеку',
    activeStatus: 'Защитная подпись журнала аудита включена. Системный ключ защищает идентификатор подписи.',
    snapshotContents: 'Сохраняет карточки, черновики, вложения, подтверждённое оформление и журнал аудита. Для восстановления нужен исходный системный ключ.',
    keyContents: 'Отдельно сохраняет файл защиты для восстановления идентификатора подписи исходной библиотеки.',
    restoreSnapshot: 'Восстанавливает копию HarmonyOS в отдельную библиотеку. Для этого нужен исходный системный ключ.',
    windowsContents: 'Импортирует карточки, черновики и вложения из копии Windows в новую библиотеку.',
    restoreKeyGuide: 'Выберите файл .backup исходной библиотеки. Для восстановления нужен исходный системный ключ.'
  }
};

export function libraryPresentation(locale: string): LibraryPresentation {
  return copy[locale] ?? copy['en'];
}
