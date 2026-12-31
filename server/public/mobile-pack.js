// Read-only MEMFS backing for Godot PCKs. All files share the decoded-page budget.
(() => {
    const decoded = new Map();
    const budget = 6;
    let mountedBytes = 0;
    window.aiproPackMemory = () => ({
        mountedPageBytes: mountedBytes,
        decodedCacheBytes: Array.from(decoded.values()).reduce((sum, bytes) => sum + bytes.byteLength, 0),
    });
    function bytesOf(page) {
        if (!page.gzip) return page.bytes;
        let bytes = decoded.get(page);
        if (bytes) decoded.delete(page);
        else {
            if (decoded.size >= budget) decoded.delete(decoded.keys().next().value);
            bytes = window.pako.ungzip(page.bytes);
            if (bytes.length !== page.length) throw Error("Unexpected mobile pack page length");
        }
        decoded.set(page, bytes);
        return bytes;
    }
    window.aiproMountPack = (fs, path, file) => {
        const pages = file.pages;
        const size = file.size;
        const stride = pages[0].length;
        function readInto(target, offset, length, position) {
            const count = Math.max(0, Math.min(size - position, length));
            for (let copied = 0; copied < count;) {
                const index = Math.floor(position / stride);
                const start = position - index * stride;
                const page = bytesOf(pages[index]);
                const end = Math.min(page.length, start + count - copied);
                target.set(page.subarray(start, end), offset + copied);
                copied += end - start;
                position += end - start;
            }
            return count;
        }
        const node = fs.create(path, 0o444);
        mountedBytes += pages.reduce((sum, page) => sum + page.bytes.byteLength, 0);
        node.usedBytes = size;
        // MEMFS mmap uses contents.subarray for partial mappings.
        node.contents = {length:size, subarray(start = 0, end = size) {
            const value = new Uint8Array(end - start);
            readInto(value, 0, value.length, start);
            return value;
        }};
        node.stream_ops = {...node.stream_ops,
            read: (_stream, target, offset, length, position) => readInto(target, offset, length, position),
            mmap(stream, length, position, prot, flags) {
                // The stock mmap implementation also handles mappings covering an entire file.
                const contents = node.contents;
                node.contents = contents.subarray(Math.min(size, position), Math.min(size, position + length));
                try { return fs.filesystems.MEMFS.stream_ops.mmap(stream, length, 0, prot, flags); }
                finally { node.contents = contents; }
            },
        };
    };
})();
