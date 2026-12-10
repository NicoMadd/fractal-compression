package implementations.java.compression.src.utils.files.readers;

import java.io.BufferedInputStream;
import java.io.DataInputStream;
import java.io.EOFException;
import java.io.FileInputStream;
import java.io.FileNotFoundException;
import java.io.IOException;
import java.nio.charset.StandardCharsets;

public class BinarySequenceReader implements SequenceInput {

    DataInputStream bis;

    public BinarySequenceReader(String path) throws FileNotFoundException {
        this(new FileInputStream(path));
    }

    public BinarySequenceReader(FileInputStream bis) {
        this.bis = new DataInputStream(new BufferedInputStream(bis));
    }

    public byte[] readNBytes(int n) throws IOException {
        return this.bis.readNBytes(n);
    }

    public byte read() throws IOException {
        return (byte) this.bis.read();
    }

    public boolean nextCharIs(char value) throws IOException {
        this.bis.mark(1);
        char readValue = (char) this.bis.read();
        // System.out.println("reading next char: " + readValue + " " + (int)
        // readValue);
        boolean isEqual = readValue == value;
        this.bis.reset();
        return isEqual;
    }

    @Override
    public char readChar() throws IOException {
        int b = bis.read();
        if (b < 0) {
            throw new EOFException();
        }
        return (char) (b & 0xFF);
    }

    @Override
    public String readString(int utf8ByteCount) throws IOException {
        byte[] bytes = readNBytes(utf8ByteCount);
        return new String(bytes, StandardCharsets.UTF_8);
    }

    @Override
    public short readShort() throws IOException {
        return this.bis.readShort();
    }

    @Override
    public int readInt() throws IOException {
        return this.bis.readInt();
    }

    @Override
    public float readFloat() throws IOException {
        return this.bis.readFloat();
    }

    @Override
    public void space() throws IOException {
        int c = bis.read();
        if (c < 0) {
            throw new EOFException();
        }
        if (c != ' ') {
            throw new IOException("expected space (0x20), got 0x" + Integer.toHexString(c));
        }
    }

    @Override
    public void bl() throws IOException {
        int c = bis.read();
        if (c < 0) {
            throw new EOFException();
        }
        if (c != '\n') {
            throw new IOException("expected newline (0x0a), got 0x" + Integer.toHexString(c));
        }
    }

    @Override
    public void close() throws IOException {
        bis.close();
    }
}
