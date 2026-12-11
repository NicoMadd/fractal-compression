#pragma once

#include <fstream>
#include <string>
#include <vector>
#include "../mapping/fractal-mapping.hpp"
#include "../../files/writers/sequence-output.hpp"
#include "../../files/readers/sequence-reader.hpp"

using namespace std;

class Codebook {


    public:
        Codebook();
        Codebook(int rangeSize, int domainSize, vector<FractalMapping>* mappings);

        int getRangeSize() const { return rangeSize; }
        int getDomainSize() const { return domainSize; }
        const vector<FractalMapping>& getMappings() const { return mappings; }

        void save(string path);
        void read(string path);

    protected:
        int rangeSize;
        int domainSize;
        vector<FractalMapping> mappings;

        int kTransformationTypeCount = 8;


        virtual void serialize(SequenceOutput& out) = 0;
        virtual void deserialize(SequenceReader& in) = 0;

};


class TextCodebook : public Codebook {
    public:
        using Codebook::Codebook;
    
    protected:
        void serialize(SequenceOutput& out) override;
        void deserialize(SequenceReader& in) override;
    
};

class BinaryCodebook : public Codebook {
    public:
        using Codebook::Codebook;
    protected:
        void serialize(SequenceOutput& out) override;
        void deserialize(SequenceReader& in) override;
};
