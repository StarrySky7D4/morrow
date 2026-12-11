-- Only for tests reconstructing a disposable pre-v22 database.
DROP TRIGGER IF EXISTS changes_history_card_add;
DROP TRIGGER IF EXISTS changes_history_card_remove;
DROP TABLE IF EXISTS changes_history_heads;
DROP TABLE IF EXISTS changes_history_cards;
DROP TABLE IF EXISTS channel_ack_receipts;
DROP TABLE IF EXISTS channel_checkpoints;
DROP TABLE IF EXISTS file_content_receipts;
DROP TABLE IF EXISTS file_mutation_content;
