"""Read native trial output without losing oversized samples or decision traces."""
import re


class TrialLines:
    """Reassemble long_records.lua output before decoding UTF-8, across polls."""
    record = re.compile(rb"^(\[[\d:]+\]: )(\[WickerTrace\] |\[Training\] SAMPLE )")
    part = re.compile(rb"^\[[\d:]+\]: \[WickerLong\] (\d+)/(\d+) (.*)\t$")

    def __init__(self):
        self.pending = None

    def feed(self, data, final=False):
        output = []
        for line in data.split(b"\n"):
            if not line:
                continue
            piece = self.part.match(line)
            if piece:
                i, count = int(piece[1]), int(piece[2])
                if not self.pending or i != len(self.parts)+1 or i > count or (i > 1 and count != self.count):
                    raise ValueError("Unexpected or missing trial log fragment")
                self.count = count
                self.parts.append(piece[3])
                if i == count:
                    whole = self.stamp+b"".join(self.parts)
                    if not whole.startswith(self.pending):
                        raise ValueError("Trial fragment does not match original log")
                    output.append(whole+b"\n")
                    self.pending = None
                continue
            match = self.record.match(line)
            if match and len(line.rstrip(b"\t"))-len(match[1]) > 3600:
                if self.pending:
                    raise ValueError("Missing long trial record")
                self.pending, self.stamp, self.parts = line.rstrip(b"\t"), match[1], []
            else:
                output.append(line+b"\n")
        if final and self.pending:
            raise ValueError("Incomplete long trial record at shutdown")
        return b"".join(output).decode(errors="replace")


def log_lines(stream):
    """Merge adjacent copies on disk, preserving line numbers and older plain logs."""
    reader = TrialLines()
    pending = None
    for line in stream:
        if pending:
            if reader.part.match(line.rstrip(b"\n")):
                reader.feed(pending)
            else:
                yield pending.decode(errors="replace")
            pending = None
        if reader.pending:
            record = reader.feed(line)
            if record:
                yield record
                for _ in reader.parts:
                    yield "\n"
            continue
        if len(line) > 3600 and reader.record.match(line):
            pending = line
        else:
            yield line.decode(errors="replace")
    if pending:
        yield pending.decode(errors="replace")
    reader.feed(b"", final=True)
