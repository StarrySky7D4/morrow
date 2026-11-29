typedef CodexModelOption = ({String id, String label, bool isDefault});

class CodexReadResult {
  const CodexReadResult(this.text, {this.image});
  final String text;
  final String? image;
}

const morrowReadName = 'morrow_read';
const morrowReadDescription =
    'Read a page of the current long question (question), a linked card (card:N), an attachment listed on that card (card:N/attachment:M), a previous turn (turn:N), or the history index (history). Start at offset 0; use next_offset for further text or PDF pages. Image reads return the actual image.';
const morrowReadSchema = <String, Object>{
  'type': 'object',
  'properties': {
    'ref': {'type': 'string'},
    'offset': {'type': 'integer', 'minimum': 0},
  },
  'required': ['ref', 'offset'],
  'additionalProperties': false,
};
