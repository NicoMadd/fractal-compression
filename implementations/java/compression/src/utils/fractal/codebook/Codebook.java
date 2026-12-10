package implementations.java.compression.src.utils.fractal.codebook;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

import implementations.java.compression.src.utils.files.readers.SequenceInput;
import implementations.java.compression.src.utils.files.writers.SequenceOutput;
import implementations.java.compression.src.utils.fractal.mapping.FractalMapping;
import implementations.java.compression.src.utils.fractal.transformation.TransformationType;

public abstract class Codebook {

    /**
     * Subfolder under each stem’s {@code processes/java/<stem>/} for
     * geometry-specific binary {@code .bfc} and text {@code .fc} codebooks.
     */
    public static final String CODEBOOKS_SUBDIR = "codebooks";

    protected int rangeSize;
    protected int domainSize;
    protected List<FractalMapping> mappings;
    protected CodebookType codebookType;

    protected String MAGIC_NUMBER = "FC";

    public Codebook(CodebookType codebookType, int rangeSize, int domainSize, List<FractalMapping> mappings) {
        this.codebookType = codebookType;
        this.rangeSize = rangeSize;
        this.domainSize = domainSize;
        this.mappings = mappings;
    }

    protected abstract SequenceInput createSequenceInput(String path) throws IOException;

    /**
     * This constructor initializes the Codebook based on a path
     * on where to look for the codebook serialized file.
     * 
     * @param path Path to codebook file
     */

    public Codebook(String path) {
        this.mappings = List.of();
        try (SequenceInput sr = createSequenceInput(path)) {
            deserialize(sr);
        } catch (Exception e) {
            System.out.println("Error deserializing codebook: " + e.getMessage());
            throw new RuntimeException(e);
        }
    }

    public List<FractalMapping> getMappings() {
        return this.mappings;
    }

    /** Range block edge length stored in the file header. */
    public int rangeSize() {
        return rangeSize;
    }

    /** Domain block edge length stored in the file header. */
    public int domainSize() {
        return domainSize;
    }

    /**
     * Canonical on-disk path for this range/domain geometry under a stem’s
     * {@code processes/java/<stem>/} folder
     * ({@link #CODEBOOKS_SUBDIR} subdirectory).
     */
    public static Path pathForGeometry(Path runDir, CodebookType ct, int rangeSize, int domainSize) {
        return runDir.resolve(CODEBOOKS_SUBDIR)
                .resolve(String.format("codebook_r%d_d%d%s", rangeSize, domainSize, ct.getFileExtension()));
    }

    protected abstract void deserialize(SequenceInput sr) throws IOException;

    /**
     * The fractal mapping is composed of 4 ints and 2 floats.
     * 
     * @param sr
     * @return
     * @throws IOException
     */
    protected abstract FractalMapping readMapping(SequenceInput sr) throws IOException;

    protected abstract TransformationType parseTransformation(SequenceInput sr) throws IOException;

    protected abstract SequenceOutput createSequenceOutput(String path) throws IOException;

    /**
     * Serializes the Codebook into a file.
     * 
     * @param path where to save the serialization
     * @throws Exception
     */
    public void save(String path) throws Exception {
        Path p = Path.of(path);
        Path parent = p.getParent();
        if (parent != null) {
            Files.createDirectories(parent);
        }

        try (SequenceOutput sw = createSequenceOutput(path)) {
            serialize(sw);
        } catch (IOException e) {
            throw new RuntimeException(e);
        }

    }

    protected abstract void serialize(SequenceOutput sw) throws IOException;

    protected abstract void serializeMetadata(SequenceOutput sw) throws IOException;

}
