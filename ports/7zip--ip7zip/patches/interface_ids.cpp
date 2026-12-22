// The identifiers (IID_*) of the 7-Zip COM interfaces. Upstream defines them in the main file of each program, by
// including MyInitGuid.h there. Here they are an atom, so that streams, coders and formats link without the program.
#include "CPP/Common/MyInitGuid.h"

#include "CPP/7zip/ICoder.h"
#include "CPP/7zip/IPassword.h"
#include "CPP/7zip/IProgress.h"
#include "CPP/7zip/IStream.h"
#include "CPP/7zip/Archive/IArchive.h"
#include "CPP/7zip/UI/Common/IFileExtractCallback.h"

// class of all archive handlers; the byte that tells the formats apart is zero here
Z7_DEFINE_GUID(CLSID_CArchiveHandler,
    k_7zip_GUID_Data1, k_7zip_GUID_Data2, k_7zip_GUID_Data3_Common,
    0x10, 0x00, 0x00, 0x01, 0x10, 0x00, 0x00, 0x00);
