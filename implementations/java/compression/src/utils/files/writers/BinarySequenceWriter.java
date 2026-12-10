package implementations.java.compression.src.utils.files.writers;

import java.io.DataOutputStream;
import java.io.FileOutputStream;
import java.io.IOException;

public class BinarySequenceWriter implements SequenceOutput {

    private DataOutputStream dos;

    public BinarySequenceWriter(String filepath) throws IOException {
        this.dos = new DataOutputStream(new FileOutputStream(filepath));
    }

    public void write(char c) throws IOException {
        this.dos.write(c);
    }

    public void write(String text) throws IOException {
        this.dos.writeBytes(text);
    }

    public void write(short number) throws IOException {
        this.dos.writeShort(number);
    }

    public void write(int number) throws IOException {
        this.dos.writeInt(number);
    }

    public void write(float number) throws IOException {
        this.dos.writeFloat(number);
    }

    public void write(float number, int precision) throws IOException {
        this.dos.writeFloat(number);
    }

    public void space() throws IOException {
        write(' ');
    }

    public void bl() throws IOException {
        write('\n');
    }

    @Override
    public void close() throws Exception {
        this.dos.close();
    }
}
