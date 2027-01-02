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
        const {pages, size} = file;
        // Validate the whole table before replacing a previously mounted file.
        if (!Array.isArray(pages) || !pages.length || !Number.isSafeInteger(size) || size <= 0)
            throw Error("Invalid mobile pack size");
        const starts = [];
        let covered = 0;
        for (const page of pages) {
            if (!Number.isSafeInteger(page?.length) || page.length <= 0 || !page.bytes?.byteLength ||
                (!page.gzip && page.bytes.byteLength !== page.length))
                throw Error("Invalid mobile pack page");
            starts.push(covered);
            covered += page.length;
        }
        if (covered !== size) throw Error("Incomplete mobile pack page table");
        const stride = pages[0].length;
        const fixed = pages.every((page, i) => page.length === stride ||
            (i === pages.length - 1 && page.length < stride));
        function pageAt(position) {
            if (fixed) return Math.floor(position / stride);
            // In a variable-size pack division can select an exhausted page forever.
            let lo = 0, hi = starts.length;
            while (lo + 1 < hi) {
                const mid = (lo + hi) >>> 1;
                if (starts[mid] <= position) lo = mid;
                else hi = mid;
            }
            return lo;
        }
        function readInto(target, offset, length, position) {
            const count = Math.max(0, Math.min(size - position, length));
            if (!count) return 0;
            let index = pageAt(position);
            for (let copied = 0; copied < count; index++) {
                const start = position - starts[index];
                const page = bytesOf(pages[index]);
                const end = Math.min(page.length, start + count - copied);
                if (start < 0 || end <= start) throw Error("Invalid mobile pack read");
                target.set(page.subarray(start, end), offset + copied);
                copied += end - start;
                position += end - start;
            }
            return count;
        }
        // A failed load_resource_pack can leave a read-only MEMFS node behind.
        // Replace only our own pages so retrying never collides with that node.
        const previous = fs.analyzePath?.(path).object;
        if (previous?.aiproPages) {
            for (const page of previous.aiproPages) {
                decoded.delete(page);
                mountedBytes -= page.bytes.byteLength;
            }
            fs.unlink(path);
        }
        const node = fs.create(path, 0o444);
        node.aiproPages = pages;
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
