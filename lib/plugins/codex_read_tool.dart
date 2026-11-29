const morrowReadName = 'morrow_read';
const morrowReadDescription =
    'Read one page of a linked Morrow card or earlier conversation turn. Use the exact card reference, turn:N for a previous turn, or history to find earlier questions. Start at offset 0 and use next_offset for more.';
const morrowReadSchema = <String, Object>{
  'type': 'object',
  'properties': {
    'ref': {'type': 'string'},
    'offset': {'type': 'integer', 'minimum': 0},
  },
  'required': ['ref', 'offset'],
  'additionalProperties': false,
};
