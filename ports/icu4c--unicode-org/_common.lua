-- Unified Fine-Grained Atomic Build Engine for `ports/icu4c--unicode-org/*` (76.1 & 72.1).
-- Architecture (ZERO ./configure, ZERO patch-configure.py, ZERO Python build dep, ZERO bloated >5-file atoms!):
--   L0 `ports/icu4c--unicode-org/headers`     : installs public `unicode/*.h` + `layout/*.h` headers
--   L1 `ports/icu4c--unicode-org/stubdata`    : 1 file (`stubdata/stubdata.cpp`) -> `libicudata`
--   L1 `ports/icu4c--unicode-org/uc-*` (45)   : every atom <= 5 files, 100% disjoint partition of all 201 `common/*.cpp`
--   L2 `ports/icu4c--unicode-org/uc`          : thin zero-recompile assembly of `libicuuc`
--   L1 `ports/icu4c--unicode-org/i18n-*` (61) : every atom <= 5 files, 100% disjoint partition of all 254 `i18n/*.cpp`
--   L2 `ports/icu4c--unicode-org/i18n`        : thin zero-recompile assembly of `libicui18n`
--   L1 `ports/icu4c--unicode-org/io-*` (3)    : 4 files each, 100% disjoint partition of all 12 `io/*.cpp`
--   L2 `ports/icu4c--unicode-org/io`          : thin zero-recompile assembly of `libicuio`
--   L1 `ports/icu4c--unicode-org/layoutex`    : 5 files (`layoutex/*.cpp`) -> `libiculx`
--   Root `ports/icu4c--unicode-org`           : thin umbrella exporting `ICUConfig.cmake` (`ICU::data/uc/i18n/io`) & `.pc`
local util = require("gcpkg.util")
local M = {}

-- Complete 100% disjoint classification of all 473 ICU4C 76.1 (and 457 72.1) source files.
M.SOURCE_MAP = {
    -- stubdata (1)
    ["stubdata/stubdata.cpp"] = "stubdata",
    -- layoutex (5)
    ["layoutex/LXUtilities.cpp"] = "layoutex",
    ["layoutex/ParagraphLayout.cpp"] = "layoutex",
    ["layoutex/RunArrays.cpp"] = "layoutex",
    ["layoutex/playout.cpp"] = "layoutex",
    ["layoutex/plruns.cpp"] = "layoutex",
    -- io (12 files across 3 atoms, 4 files each)
    ["io/locbund.cpp"] = "io-core",
    ["io/ucln_io.cpp"] = "io-core",
    ["io/ufile.cpp"] = "io-core",
    ["io/ufmt_cmn.cpp"] = "io-core",
    ["io/sprintf.cpp"] = "io-printf",
    ["io/uprintf.cpp"] = "io-printf",
    ["io/uprntf_p.cpp"] = "io-printf",
    ["io/ustdio.cpp"] = "io-printf",
    ["io/sscanf.cpp"] = "io-scanf",
    ["io/uscanf.cpp"] = "io-scanf",
    ["io/uscanf_p.cpp"] = "io-scanf",
    ["io/ustream.cpp"] = "io-scanf",
    -- common / libicuuc (201 files across 45 atoms, <= 5 files each)
    ["common/brkeng.cpp"] = "uc-brkiter-dict",
    ["common/brkiter.cpp"] = "uc-brkiter-dict",
    ["common/dictbe.cpp"] = "uc-brkiter-dict",
    ["common/dictionarydata.cpp"] = "uc-brkiter-dict",
    ["common/filteredbrk.cpp"] = "uc-brkiter-dict",
    ["common/lstmbe.cpp"] = "uc-brkiter-rbbi",
    ["common/mlbe.cpp"] = "uc-brkiter-rbbi",
    ["common/rbbi.cpp"] = "uc-brkiter-rbbi",
    ["common/rbbi_cache.cpp"] = "uc-brkiter-rbbi",
    ["common/rbbidata.cpp"] = "uc-brkiter-rbbi",
    ["common/rbbinode.cpp"] = "uc-brkiter-compiler",
    ["common/rbbirb.cpp"] = "uc-brkiter-compiler",
    ["common/rbbiscan.cpp"] = "uc-brkiter-compiler",
    ["common/rbbisetb.cpp"] = "uc-brkiter-compiler",
    ["common/rbbistbl.cpp"] = "uc-brkiter-compiler",
    ["common/rbbitblb.cpp"] = "uc-brkiter-capi",
    ["common/ubrk.cpp"] = "uc-brkiter-capi",
    ["common/appendable.cpp"] = "uc-bytestream",
    ["common/bytesinkutil.cpp"] = "uc-bytestream",
    ["common/bytestream.cpp"] = "uc-bytestream",
    ["common/charstr.cpp"] = "uc-bytestream",
    ["common/stringpiece.cpp"] = "uc-bytestream",
    ["common/ulist.cpp"] = "uc-containers",
    ["common/ustack.cpp"] = "uc-containers",
    ["common/uvector.cpp"] = "uc-containers",
    ["common/uvectr32.cpp"] = "uc-containers",
    ["common/uvectr64.cpp"] = "uc-containers",
    ["common/cstr.cpp"] = "uc-cstring",
    ["common/cstring.cpp"] = "uc-cstring",
    ["common/cwchar.cpp"] = "uc-cstring",
    ["common/uinvchar.cpp"] = "uc-cstring",
    ["common/util.cpp"] = "uc-cstring",
    ["common/errorcode.cpp"] = "uc-error",
    ["common/icudataver.cpp"] = "uc-error",
    ["common/icuplug.cpp"] = "uc-error",
    ["common/umath.cpp"] = "uc-error",
    ["common/utypes.cpp"] = "uc-error",
    ["common/uarrsort.cpp"] = "uc-hash",
    ["common/uenum.cpp"] = "uc-hash",
    ["common/uhash.cpp"] = "uc-hash",
    ["common/uhash_us.cpp"] = "uc-hash",
    ["common/unifiedcache.cpp"] = "uc-hash",
    ["common/punycode.cpp"] = "uc-idna",
    ["common/uidna.cpp"] = "uc-idna",
    ["common/usprep.cpp"] = "uc-idna",
    ["common/uts46.cpp"] = "uc-idna",
    ["common/localebuilder.cpp"] = "uc-locale-matcher",
    ["common/localematcher.cpp"] = "uc-locale-matcher",
    ["common/localeprioritylist.cpp"] = "uc-locale-matcher",
    ["common/locavailable.cpp"] = "uc-locale-matcher",
    ["common/locbased.cpp"] = "uc-locale-matcher",
    ["common/locdispnames.cpp"] = "uc-locale-id",
    ["common/locdistance.cpp"] = "uc-locale-id",
    ["common/locdspnm.cpp"] = "uc-locale-id",
    ["common/locid.cpp"] = "uc-locale-id",
    ["common/loclikely.cpp"] = "uc-locale-id",
    ["common/loclikelysubtags.cpp"] = "uc-locale-subtags",
    ["common/locmap.cpp"] = "uc-locale-subtags",
    ["common/locresdata.cpp"] = "uc-locale-subtags",
    ["common/locutil.cpp"] = "uc-locale-subtags",
    ["common/lsr.cpp"] = "uc-locale-subtags",
    ["common/uloc.cpp"] = "uc-locale-capi",
    ["common/uloc_keytype.cpp"] = "uc-locale-capi",
    ["common/uloc_tag.cpp"] = "uc-locale-capi",
    ["common/ulocale.cpp"] = "uc-locale-capi",
    ["common/ulocbuilder.cpp"] = "uc-locale-capi",
    ["common/cmemory.cpp"] = "uc-memory",
    ["common/sharedobject.cpp"] = "uc-memory",
    ["common/ucln_cmn.cpp"] = "uc-memory",
    ["common/uinit.cpp"] = "uc-memory",
    ["common/uobject.cpp"] = "uc-memory",
    ["common/caniter.cpp"] = "uc-norm-engine",
    ["common/filterednormalizer2.cpp"] = "uc-norm-engine",
    ["common/loadednormalizer2impl.cpp"] = "uc-norm-engine",
    ["common/normalizer2.cpp"] = "uc-norm-engine",
    ["common/normalizer2impl.cpp"] = "uc-norm-engine",
    ["common/normlzr.cpp"] = "uc-norm-capi",
    ["common/unorm.cpp"] = "uc-norm-capi",
    ["common/unormcmp.cpp"] = "uc-norm-capi",
    ["common/putil.cpp"] = "uc-platform",
    ["common/umapfile.cpp"] = "uc-platform",
    ["common/umutex.cpp"] = "uc-platform",
    ["common/utrace.cpp"] = "uc-platform",
    ["common/wintz.cpp"] = "uc-platform",
    ["common/messagepattern.cpp"] = "uc-resbund-core",
    ["common/resbund.cpp"] = "uc-resbund-core",
    ["common/resbund_cnv.cpp"] = "uc-resbund-core",
    ["common/resource.cpp"] = "uc-resbund-core",
    ["common/restrace.cpp"] = "uc-resbund-core",
    ["common/ucat.cpp"] = "uc-resbund-data",
    ["common/ucurr.cpp"] = "uc-resbund-data",
    ["common/ures_cnv.cpp"] = "uc-resbund-data",
    ["common/uresbund.cpp"] = "uc-resbund-data",
    ["common/uresdata.cpp"] = "uc-resbund-data",
    ["common/edits.cpp"] = "uc-schriter",
    ["common/parsepos.cpp"] = "uc-schriter",
    ["common/ruleiter.cpp"] = "uc-schriter",
    ["common/schriter.cpp"] = "uc-schriter",
    ["common/simpleformatter.cpp"] = "uc-schriter",
    ["common/serv.cpp"] = "uc-serv-core",
    ["common/servlk.cpp"] = "uc-serv-core",
    ["common/servlkf.cpp"] = "uc-serv-core",
    ["common/servls.cpp"] = "uc-serv-core",
    ["common/servnotf.cpp"] = "uc-serv-core",
    ["common/servrbf.cpp"] = "uc-serv-factories",
    ["common/servslkf.cpp"] = "uc-serv-factories",
    ["common/bytestrie.cpp"] = "uc-trie-bytes",
    ["common/bytestriebuilder.cpp"] = "uc-trie-bytes",
    ["common/bytestrieiterator.cpp"] = "uc-trie-bytes",
    ["common/stringtriebuilder.cpp"] = "uc-trie-bytes",
    ["common/ucharstrie.cpp"] = "uc-trie-bytes",
    ["common/ucharstriebuilder.cpp"] = "uc-trie-codepoint",
    ["common/ucharstrieiterator.cpp"] = "uc-trie-codepoint",
    ["common/ucptrie.cpp"] = "uc-trie-codepoint",
    ["common/umutablecptrie.cpp"] = "uc-trie-codepoint",
    ["common/utrie.cpp"] = "uc-trie-codepoint",
    ["common/utrie2.cpp"] = "uc-trie-legacy",
    ["common/utrie2_builder.cpp"] = "uc-trie-legacy",
    ["common/utrie_swap.cpp"] = "uc-trie-legacy",
    ["common/ubidi.cpp"] = "uc-ubidi",
    ["common/ubidi_props.cpp"] = "uc-ubidi",
    ["common/ubidiln.cpp"] = "uc-ubidi",
    ["common/ubiditransform.cpp"] = "uc-ubidi",
    ["common/ubidiwrt.cpp"] = "uc-ubidi",
    ["common/ucase.cpp"] = "uc-ucase",
    ["common/ucasemap.cpp"] = "uc-ucase",
    ["common/ucasemap_titlecase_brkiter.cpp"] = "uc-ucase",
    ["common/ucnv.cpp"] = "uc-ucnv-core",
    ["common/ucnv2022.cpp"] = "uc-ucnv-core",
    ["common/ucnv_bld.cpp"] = "uc-ucnv-core",
    ["common/ucnv_cb.cpp"] = "uc-ucnv-core",
    ["common/ucnv_cnv.cpp"] = "uc-ucnv-core",
    ["common/ucnv_ct.cpp"] = "uc-ucnv-ext",
    ["common/ucnv_err.cpp"] = "uc-ucnv-ext",
    ["common/ucnv_ext.cpp"] = "uc-ucnv-ext",
    ["common/ucnv_io.cpp"] = "uc-ucnv-ext",
    ["common/ucnv_lmb.cpp"] = "uc-ucnv-ext",
    ["common/ucnv_set.cpp"] = "uc-ucnv-utf",
    ["common/ucnv_u16.cpp"] = "uc-ucnv-utf",
    ["common/ucnv_u32.cpp"] = "uc-ucnv-utf",
    ["common/ucnv_u7.cpp"] = "uc-ucnv-utf",
    ["common/ucnv_u8.cpp"] = "uc-ucnv-utf",
    ["common/ucnvbocu.cpp"] = "uc-ucnv-regional",
    ["common/ucnvdisp.cpp"] = "uc-ucnv-regional",
    ["common/ucnvhz.cpp"] = "uc-ucnv-regional",
    ["common/ucnvisci.cpp"] = "uc-ucnv-regional",
    ["common/ucnvlat1.cpp"] = "uc-ucnv-regional",
    ["common/ucnvmbcs.cpp"] = "uc-ucnv-mbcs",
    ["common/ucnvscsu.cpp"] = "uc-ucnv-mbcs",
    ["common/ucnvsel.cpp"] = "uc-ucnv-mbcs",
    ["common/ucmndata.cpp"] = "uc-udata",
    ["common/ucol_swp.cpp"] = "uc-udata",
    ["common/udata.cpp"] = "uc-udata",
    ["common/udatamem.cpp"] = "uc-udata",
    ["common/udataswp.cpp"] = "uc-udata",
    ["common/bmpset.cpp"] = "uc-uniset-core",
    ["common/static_unicode_sets.cpp"] = "uc-uniset-core",
    ["common/unifilt.cpp"] = "uc-uniset-core",
    ["common/unifunct.cpp"] = "uc-uniset-core",
    ["common/uniset.cpp"] = "uc-uniset-core",
    ["common/uniset_closure.cpp"] = "uc-uniset-props",
    ["common/uniset_props.cpp"] = "uc-uniset-props",
    ["common/unisetspan.cpp"] = "uc-uniset-props",
    ["common/uset.cpp"] = "uc-uniset-props",
    ["common/uset_props.cpp"] = "uc-uniset-props",
    ["common/usetiter.cpp"] = "uc-uniset-iter",
    ["common/unistr.cpp"] = "uc-unistr-core",
    ["common/unistr_case.cpp"] = "uc-unistr-core",
    ["common/unistr_case_locale.cpp"] = "uc-unistr-core",
    ["common/unistr_cnv.cpp"] = "uc-unistr-core",
    ["common/unistr_props.cpp"] = "uc-unistr-core",
    ["common/unistr_titlecase_brkiter.cpp"] = "uc-unistr-titlecase",
    ["common/ustrtrns.cpp"] = "uc-unistr-titlecase",
    ["common/characterproperties.cpp"] = "uc-uprops-tables",
    ["common/emojiprops.cpp"] = "uc-uprops-tables",
    ["common/patternprops.cpp"] = "uc-uprops-tables",
    ["common/propname.cpp"] = "uc-uprops-tables",
    ["common/propsvec.cpp"] = "uc-uprops-tables",
    ["common/uchar.cpp"] = "uc-uprops-names",
    ["common/unames.cpp"] = "uc-uprops-names",
    ["common/uprops.cpp"] = "uc-uprops-names",
    ["common/util_props.cpp"] = "uc-uprops-names",
    ["common/usc_impl.cpp"] = "uc-uscript",
    ["common/uscript.cpp"] = "uc-uscript",
    ["common/uscript_props.cpp"] = "uc-uscript",
    ["common/ushape.cpp"] = "uc-uscript",
    ["common/dtintrv.cpp"] = "uc-ustring-convert",
    ["common/pluralmap.cpp"] = "uc-ustring-convert",
    ["common/ustr_cnv.cpp"] = "uc-ustring-convert",
    ["common/ustr_titlecase_brkiter.cpp"] = "uc-ustring-convert",
    ["common/ustr_wcs.cpp"] = "uc-ustring-convert",
    ["common/ustrcase.cpp"] = "uc-ustring-case",
    ["common/ustrcase_locale.cpp"] = "uc-ustring-case",
    ["common/ustrenum.cpp"] = "uc-ustring-case",
    ["common/ustrfmt.cpp"] = "uc-ustring-case",
    ["common/ustring.cpp"] = "uc-ustring-case",
    ["common/chariter.cpp"] = "uc-utf",
    ["common/uchriter.cpp"] = "uc-utf",
    ["common/uiter.cpp"] = "uc-utf",
    ["common/utext.cpp"] = "uc-utf",
    ["common/utf_impl.cpp"] = "uc-utf",
    -- i18n / libicui18n (254 files across 61 atoms, <= 5 files each)
    ["i18n/astro.cpp"] = "i18n-calendar-base",
    ["i18n/calendar.cpp"] = "i18n-calendar-base",
    ["i18n/cecal.cpp"] = "i18n-calendar-base",
    ["i18n/erarules.cpp"] = "i18n-calendar-base",
    ["i18n/ucal.cpp"] = "i18n-calendar-base",
    ["i18n/buddhcal.cpp"] = "i18n-calendar-lunisolar",
    ["i18n/chnsecal.cpp"] = "i18n-calendar-lunisolar",
    ["i18n/coptccal.cpp"] = "i18n-calendar-lunisolar",
    ["i18n/dangical.cpp"] = "i18n-calendar-lunisolar",
    ["i18n/ethpccal.cpp"] = "i18n-calendar-lunisolar",
    ["i18n/gregocal.cpp"] = "i18n-calendar-gregorian",
    ["i18n/gregoimp.cpp"] = "i18n-calendar-gregorian",
    ["i18n/hebrwcal.cpp"] = "i18n-calendar-gregorian",
    ["i18n/indiancal.cpp"] = "i18n-calendar-gregorian",
    ["i18n/islamcal.cpp"] = "i18n-calendar-gregorian",
    ["i18n/iso8601cal.cpp"] = "i18n-calendar-iso-era",
    ["i18n/japancal.cpp"] = "i18n-calendar-iso-era",
    ["i18n/persncal.cpp"] = "i18n-calendar-iso-era",
    ["i18n/taiwncal.cpp"] = "i18n-calendar-iso-era",
    ["i18n/alphaindex.cpp"] = "i18n-collation-api",
    ["i18n/bocsu.cpp"] = "i18n-collation-api",
    ["i18n/coleitr.cpp"] = "i18n-collation-api",
    ["i18n/coll.cpp"] = "i18n-collation-api",
    ["i18n/collation.cpp"] = "i18n-collation-api",
    ["i18n/collationbuilder.cpp"] = "i18n-collation-data",
    ["i18n/collationcompare.cpp"] = "i18n-collation-data",
    ["i18n/collationdata.cpp"] = "i18n-collation-data",
    ["i18n/collationdatabuilder.cpp"] = "i18n-collation-data",
    ["i18n/collationdatareader.cpp"] = "i18n-collation-data",
    ["i18n/collationdatawriter.cpp"] = "i18n-collation-fastlatin",
    ["i18n/collationfastlatin.cpp"] = "i18n-collation-fastlatin",
    ["i18n/collationfastlatinbuilder.cpp"] = "i18n-collation-fastlatin",
    ["i18n/collationfcd.cpp"] = "i18n-collation-fastlatin",
    ["i18n/collationiterator.cpp"] = "i18n-collation-fastlatin",
    ["i18n/collationkeys.cpp"] = "i18n-collation-rules",
    ["i18n/collationroot.cpp"] = "i18n-collation-rules",
    ["i18n/collationrootelements.cpp"] = "i18n-collation-rules",
    ["i18n/collationruleparser.cpp"] = "i18n-collation-rules",
    ["i18n/collationsets.cpp"] = "i18n-collation-rules",
    ["i18n/collationsettings.cpp"] = "i18n-collation-tailoring",
    ["i18n/collationtailoring.cpp"] = "i18n-collation-tailoring",
    ["i18n/collationweights.cpp"] = "i18n-collation-tailoring",
    ["i18n/rulebasedcollator.cpp"] = "i18n-collation-tailoring",
    ["i18n/sortkey.cpp"] = "i18n-collation-tailoring",
    ["i18n/ucol.cpp"] = "i18n-collation-capi",
    ["i18n/ucol_res.cpp"] = "i18n-collation-capi",
    ["i18n/ucol_sit.cpp"] = "i18n-collation-capi",
    ["i18n/ucoleitr.cpp"] = "i18n-collation-capi",
    ["i18n/uitercollationiterator.cpp"] = "i18n-collation-capi",
    ["i18n/utf16collationiterator.cpp"] = "i18n-collation-utf",
    ["i18n/utf8collationiterator.cpp"] = "i18n-collation-utf",
    ["i18n/csdetect.cpp"] = "i18n-csdet-mbcs",
    ["i18n/csmatch.cpp"] = "i18n-csdet-mbcs",
    ["i18n/csr2022.cpp"] = "i18n-csdet-mbcs",
    ["i18n/csrecog.cpp"] = "i18n-csdet-mbcs",
    ["i18n/csrmbcs.cpp"] = "i18n-csdet-mbcs",
    ["i18n/csrsbcs.cpp"] = "i18n-csdet-unicode",
    ["i18n/csrucode.cpp"] = "i18n-csdet-unicode",
    ["i18n/csrutf8.cpp"] = "i18n-csdet-unicode",
    ["i18n/inputext.cpp"] = "i18n-csdet-unicode",
    ["i18n/ucsdet.cpp"] = "i18n-csdet-unicode",
    ["i18n/curramt.cpp"] = "i18n-currency",
    ["i18n/currfmt.cpp"] = "i18n-currency",
    ["i18n/currpinf.cpp"] = "i18n-currency",
    ["i18n/currunit.cpp"] = "i18n-currency",
    ["i18n/datefmt.cpp"] = "i18n-datefmt-interval",
    ["i18n/dayperiodrules.cpp"] = "i18n-datefmt-interval",
    ["i18n/dtfmtsym.cpp"] = "i18n-datefmt-interval",
    ["i18n/dtitvfmt.cpp"] = "i18n-datefmt-interval",
    ["i18n/dtitvinf.cpp"] = "i18n-datefmt-interval",
    ["i18n/dtptngen.cpp"] = "i18n-datefmt-pattern",
    ["i18n/reldatefmt.cpp"] = "i18n-datefmt-pattern",
    ["i18n/reldtfmt.cpp"] = "i18n-datefmt-pattern",
    ["i18n/smpdtfmt.cpp"] = "i18n-datefmt-pattern",
    ["i18n/smpdtfst.cpp"] = "i18n-datefmt-pattern",
    ["i18n/udat.cpp"] = "i18n-datefmt-capi",
    ["i18n/udateintervalformat.cpp"] = "i18n-datefmt-capi",
    ["i18n/udatpg.cpp"] = "i18n-datefmt-capi",
    ["i18n/windtfmt.cpp"] = "i18n-datefmt-capi",
    ["i18n/decContext.cpp"] = "i18n-decnumber",
    ["i18n/decNumber.cpp"] = "i18n-decnumber",
    ["i18n/double-conversion-bignum-dtoa.cpp"] = "i18n-double-conv-dtoa",
    ["i18n/double-conversion-bignum.cpp"] = "i18n-double-conv-dtoa",
    ["i18n/double-conversion-cached-powers.cpp"] = "i18n-double-conv-dtoa",
    ["i18n/double-conversion-double-to-string.cpp"] = "i18n-double-conv-dtoa",
    ["i18n/double-conversion-fast-dtoa.cpp"] = "i18n-double-conv-dtoa",
    ["i18n/double-conversion-string-to-double.cpp"] = "i18n-double-conv-strtod",
    ["i18n/double-conversion-strtod.cpp"] = "i18n-double-conv-strtod",
    ["i18n/displayoptions.cpp"] = "i18n-format-formattable",
    ["i18n/fmtable.cpp"] = "i18n-format-formattable",
    ["i18n/fmtable_cnv.cpp"] = "i18n-format-formattable",
    ["i18n/format.cpp"] = "i18n-format-formattable",
    ["i18n/formatted_string_builder.cpp"] = "i18n-format-formattable",
    ["i18n/formattedval_iterimpl.cpp"] = "i18n-format-value",
    ["i18n/formattedval_sbimpl.cpp"] = "i18n-format-value",
    ["i18n/formattedvalue.cpp"] = "i18n-format-value",
    ["i18n/fphdlimp.cpp"] = "i18n-format-value",
    ["i18n/fpositer.cpp"] = "i18n-format-value",
    ["i18n/string_segment.cpp"] = "i18n-format-fieldpos",
    ["i18n/ufieldpositer.cpp"] = "i18n-format-fieldpos",
    ["i18n/listformatter.cpp"] = "i18n-listfmt",
    ["i18n/ulistformatter.cpp"] = "i18n-listfmt",
    ["i18n/measfmt.cpp"] = "i18n-measure-unit",
    ["i18n/measunit.cpp"] = "i18n-measure-unit",
    ["i18n/measunit_extra.cpp"] = "i18n-measure-unit",
    ["i18n/measure.cpp"] = "i18n-measure-unit",
    ["i18n/quantityformatter.cpp"] = "i18n-measure-unit",
    ["i18n/tmunit.cpp"] = "i18n-measure-converter",
    ["i18n/tmutamt.cpp"] = "i18n-measure-converter",
    ["i18n/tmutfmt.cpp"] = "i18n-measure-converter",
    ["i18n/units_complexconverter.cpp"] = "i18n-measure-converter",
    ["i18n/units_converter.cpp"] = "i18n-measure-converter",
    ["i18n/units_data.cpp"] = "i18n-measure-router",
    ["i18n/units_router.cpp"] = "i18n-measure-router",
    ["i18n/zrule.cpp"] = "i18n-timezone-zrule",
    ["i18n/msgfmt.cpp"] = "i18n-msgfmt",
    ["i18n/umsg.cpp"] = "i18n-msgfmt",
    ["i18n/messageformat2.cpp"] = "i18n-msgfmt2-model",
    ["i18n/messageformat2_arguments.cpp"] = "i18n-msgfmt2-model",
    ["i18n/messageformat2_checker.cpp"] = "i18n-msgfmt2-model",
    ["i18n/messageformat2_data_model.cpp"] = "i18n-msgfmt2-model",
    ["i18n/messageformat2_errors.cpp"] = "i18n-msgfmt2-model",
    ["i18n/messageformat2_evaluation.cpp"] = "i18n-msgfmt2-eval",
    ["i18n/messageformat2_formattable.cpp"] = "i18n-msgfmt2-eval",
    ["i18n/messageformat2_formatter.cpp"] = "i18n-msgfmt2-eval",
    ["i18n/messageformat2_function_registry.cpp"] = "i18n-msgfmt2-eval",
    ["i18n/messageformat2_parser.cpp"] = "i18n-msgfmt2-eval",
    ["i18n/messageformat2_serializer.cpp"] = "i18n-msgfmt2-serializer",
    ["i18n/number_affixutils.cpp"] = "i18n-number-affix",
    ["i18n/number_asformat.cpp"] = "i18n-number-affix",
    ["i18n/number_capi.cpp"] = "i18n-number-affix",
    ["i18n/number_compact.cpp"] = "i18n-number-affix",
    ["i18n/number_currencysymbols.cpp"] = "i18n-number-affix",
    ["i18n/number_decimalquantity.cpp"] = "i18n-number-decimal",
    ["i18n/number_decimfmtprops.cpp"] = "i18n-number-decimal",
    ["i18n/number_fluent.cpp"] = "i18n-number-decimal",
    ["i18n/number_formatimpl.cpp"] = "i18n-number-decimal",
    ["i18n/number_grouping.cpp"] = "i18n-number-decimal",
    ["i18n/number_integerwidth.cpp"] = "i18n-number-modifiers",
    ["i18n/number_longnames.cpp"] = "i18n-number-modifiers",
    ["i18n/number_mapper.cpp"] = "i18n-number-modifiers",
    ["i18n/number_modifiers.cpp"] = "i18n-number-modifiers",
    ["i18n/number_multiplier.cpp"] = "i18n-number-modifiers",
    ["i18n/number_notation.cpp"] = "i18n-number-pattern",
    ["i18n/number_output.cpp"] = "i18n-number-pattern",
    ["i18n/number_padding.cpp"] = "i18n-number-pattern",
    ["i18n/number_patternmodifier.cpp"] = "i18n-number-pattern",
    ["i18n/number_patternstring.cpp"] = "i18n-number-pattern",
    ["i18n/number_rounding.cpp"] = "i18n-number-rounding",
    ["i18n/number_scientific.cpp"] = "i18n-number-rounding",
    ["i18n/number_simple.cpp"] = "i18n-number-rounding",
    ["i18n/number_skeletons.cpp"] = "i18n-number-rounding",
    ["i18n/number_symbolswrapper.cpp"] = "i18n-number-rounding",
    ["i18n/number_usageprefs.cpp"] = "i18n-number-prefs",
    ["i18n/number_utils.cpp"] = "i18n-number-prefs",
    ["i18n/numparse_affixes.cpp"] = "i18n-numparse-core",
    ["i18n/numparse_compositions.cpp"] = "i18n-numparse-core",
    ["i18n/numparse_currency.cpp"] = "i18n-numparse-core",
    ["i18n/numparse_decimal.cpp"] = "i18n-numparse-core",
    ["i18n/numparse_impl.cpp"] = "i18n-numparse-core",
    ["i18n/numparse_parsednumber.cpp"] = "i18n-numparse-validators",
    ["i18n/numparse_scientific.cpp"] = "i18n-numparse-validators",
    ["i18n/numparse_symbols.cpp"] = "i18n-numparse-validators",
    ["i18n/numparse_validators.cpp"] = "i18n-numparse-validators",
    ["i18n/compactdecimalformat.cpp"] = "i18n-numfmt-decimal",
    ["i18n/dcfmtsym.cpp"] = "i18n-numfmt-decimal",
    ["i18n/decimfmt.cpp"] = "i18n-numfmt-decimal",
    ["i18n/numfmt.cpp"] = "i18n-numfmt-decimal",
    ["i18n/numrange_capi.cpp"] = "i18n-numfmt-decimal",
    ["i18n/numrange_fluent.cpp"] = "i18n-numfmt-range",
    ["i18n/numrange_impl.cpp"] = "i18n-numfmt-range",
    ["i18n/numsys.cpp"] = "i18n-numfmt-range",
    ["i18n/scientificnumberformatter.cpp"] = "i18n-numfmt-range",
    ["i18n/unum.cpp"] = "i18n-numfmt-range",
    ["i18n/unumsys.cpp"] = "i18n-numfmt-system",
    ["i18n/winnmfmt.cpp"] = "i18n-numfmt-system",
    ["i18n/choicfmt.cpp"] = "i18n-plural-rules",
    ["i18n/gender.cpp"] = "i18n-plural-rules",
    ["i18n/pluralranges.cpp"] = "i18n-plural-rules",
    ["i18n/plurfmt.cpp"] = "i18n-plural-rules",
    ["i18n/plurrule.cpp"] = "i18n-plural-rules",
    ["i18n/selfmt.cpp"] = "i18n-plural-select",
    ["i18n/standardplural.cpp"] = "i18n-plural-select",
    ["i18n/upluralrules.cpp"] = "i18n-plural-select",
    ["i18n/nfrs.cpp"] = "i18n-rbnf",
    ["i18n/nfrule.cpp"] = "i18n-rbnf",
    ["i18n/nfsubs.cpp"] = "i18n-rbnf",
    ["i18n/rbnf.cpp"] = "i18n-rbnf",
    ["i18n/regexcmp.cpp"] = "i18n-regex-engine",
    ["i18n/regeximp.cpp"] = "i18n-regex-engine",
    ["i18n/regexst.cpp"] = "i18n-regex-engine",
    ["i18n/regextxt.cpp"] = "i18n-regex-engine",
    ["i18n/rematch.cpp"] = "i18n-regex-engine",
    ["i18n/uregex.cpp"] = "i18n-regex-capi",
    ["i18n/uregexc.cpp"] = "i18n-regex-capi",
    ["i18n/region.cpp"] = "i18n-region",
    ["i18n/sharedbreakiterator.cpp"] = "i18n-region",
    ["i18n/ucln_in.cpp"] = "i18n-region",
    ["i18n/ulocdata.cpp"] = "i18n-region",
    ["i18n/uregion.cpp"] = "i18n-region",
    ["i18n/search.cpp"] = "i18n-search",
    ["i18n/stsearch.cpp"] = "i18n-search",
    ["i18n/usearch.cpp"] = "i18n-search",
    ["i18n/scriptset.cpp"] = "i18n-spoof",
    ["i18n/uspoof.cpp"] = "i18n-spoof",
    ["i18n/uspoof_build.cpp"] = "i18n-spoof",
    ["i18n/uspoof_conf.cpp"] = "i18n-spoof",
    ["i18n/uspoof_impl.cpp"] = "i18n-spoof",
    ["i18n/basictz.cpp"] = "i18n-timezone-olson",
    ["i18n/dtrule.cpp"] = "i18n-timezone-olson",
    ["i18n/olsontz.cpp"] = "i18n-timezone-olson",
    ["i18n/rbtz.cpp"] = "i18n-timezone-olson",
    ["i18n/simpletz.cpp"] = "i18n-timezone-olson",
    ["i18n/timezone.cpp"] = "i18n-timezone-names",
    ["i18n/tzfmt.cpp"] = "i18n-timezone-names",
    ["i18n/tzgnames.cpp"] = "i18n-timezone-names",
    ["i18n/tznames.cpp"] = "i18n-timezone-names",
    ["i18n/tznames_impl.cpp"] = "i18n-timezone-names",
    ["i18n/tzrule.cpp"] = "i18n-timezone-vzone",
    ["i18n/tztrans.cpp"] = "i18n-timezone-vzone",
    ["i18n/utmscale.cpp"] = "i18n-timezone-vzone",
    ["i18n/vtzone.cpp"] = "i18n-timezone-vzone",
    ["i18n/vzone.cpp"] = "i18n-timezone-vzone",
    ["i18n/wintzimpl.cpp"] = "i18n-timezone-meta",
    ["i18n/zonemeta.cpp"] = "i18n-timezone-meta",
    ["i18n/anytrans.cpp"] = "i18n-translit-compound",
    ["i18n/brktrans.cpp"] = "i18n-translit-compound",
    ["i18n/casetrn.cpp"] = "i18n-translit-compound",
    ["i18n/cpdtrans.cpp"] = "i18n-translit-compound",
    ["i18n/esctrn.cpp"] = "i18n-translit-compound",
    ["i18n/funcrepl.cpp"] = "i18n-translit-builtin",
    ["i18n/name2uni.cpp"] = "i18n-translit-builtin",
    ["i18n/nortrans.cpp"] = "i18n-translit-builtin",
    ["i18n/nultrans.cpp"] = "i18n-translit-builtin",
    ["i18n/quant.cpp"] = "i18n-translit-builtin",
    ["i18n/rbt.cpp"] = "i18n-translit-rbt",
    ["i18n/rbt_data.cpp"] = "i18n-translit-rbt",
    ["i18n/rbt_pars.cpp"] = "i18n-translit-rbt",
    ["i18n/rbt_rule.cpp"] = "i18n-translit-rbt",
    ["i18n/rbt_set.cpp"] = "i18n-translit-rbt",
    ["i18n/remtrans.cpp"] = "i18n-translit-matcher",
    ["i18n/repattrn.cpp"] = "i18n-translit-matcher",
    ["i18n/strmatch.cpp"] = "i18n-translit-matcher",
    ["i18n/strrepl.cpp"] = "i18n-translit-matcher",
    ["i18n/titletrn.cpp"] = "i18n-translit-matcher",
    ["i18n/tolowtrn.cpp"] = "i18n-translit-registry",
    ["i18n/toupptrn.cpp"] = "i18n-translit-registry",
    ["i18n/translit.cpp"] = "i18n-translit-registry",
    ["i18n/transreg.cpp"] = "i18n-translit-registry",
    ["i18n/tridpars.cpp"] = "i18n-translit-registry",
    ["i18n/unesctrn.cpp"] = "i18n-translit-capi",
    ["i18n/uni2name.cpp"] = "i18n-translit-capi",
    ["i18n/utrans.cpp"] = "i18n-translit-capi",
    ["i18n/ztrans.cpp"] = "i18n-translit-capi",
}

M.UC_ATOMS = {
    "uc-brkiter-dict",
    "uc-brkiter-rbbi",
    "uc-brkiter-compiler",
    "uc-brkiter-capi",
    "uc-bytestream",
    "uc-containers",
    "uc-cstring",
    "uc-error",
    "uc-hash",
    "uc-idna",
    "uc-locale-matcher",
    "uc-locale-id",
    "uc-locale-subtags",
    "uc-locale-capi",
    "uc-memory",
    "uc-norm-engine",
    "uc-norm-capi",
    "uc-platform",
    "uc-resbund-core",
    "uc-resbund-data",
    "uc-schriter",
    "uc-serv-core",
    "uc-serv-factories",
    "uc-trie-bytes",
    "uc-trie-codepoint",
    "uc-trie-legacy",
    "uc-ubidi",
    "uc-ucase",
    "uc-ucnv-core",
    "uc-ucnv-ext",
    "uc-ucnv-utf",
    "uc-ucnv-regional",
    "uc-ucnv-mbcs",
    "uc-udata",
    "uc-uniset-core",
    "uc-uniset-props",
    "uc-uniset-iter",
    "uc-unistr-core",
    "uc-unistr-titlecase",
    "uc-uprops-tables",
    "uc-uprops-names",
    "uc-uscript",
    "uc-ustring-convert",
    "uc-ustring-case",
    "uc-utf",
}

M.I18N_ATOMS = {
    "i18n-calendar-base",
    "i18n-calendar-lunisolar",
    "i18n-calendar-gregorian",
    "i18n-calendar-iso-era",
    "i18n-collation-api",
    "i18n-collation-data",
    "i18n-collation-fastlatin",
    "i18n-collation-rules",
    "i18n-collation-tailoring",
    "i18n-collation-capi",
    "i18n-collation-utf",
    "i18n-csdet-mbcs",
    "i18n-csdet-unicode",
    "i18n-currency",
    "i18n-datefmt-interval",
    "i18n-datefmt-pattern",
    "i18n-datefmt-capi",
    "i18n-decnumber",
    "i18n-double-conv-dtoa",
    "i18n-double-conv-strtod",
    "i18n-format-formattable",
    "i18n-format-value",
    "i18n-format-fieldpos",
    "i18n-listfmt",
    "i18n-measure-unit",
    "i18n-measure-converter",
    "i18n-measure-router",
    "i18n-timezone-zrule",
    "i18n-msgfmt",
    "i18n-msgfmt2-model",
    "i18n-msgfmt2-eval",
    "i18n-msgfmt2-serializer",
    "i18n-number-affix",
    "i18n-number-decimal",
    "i18n-number-modifiers",
    "i18n-number-pattern",
    "i18n-number-rounding",
    "i18n-number-prefs",
    "i18n-numparse-core",
    "i18n-numparse-validators",
    "i18n-numfmt-decimal",
    "i18n-numfmt-range",
    "i18n-numfmt-system",
    "i18n-plural-rules",
    "i18n-plural-select",
    "i18n-rbnf",
    "i18n-regex-engine",
    "i18n-regex-capi",
    "i18n-region",
    "i18n-search",
    "i18n-spoof",
    "i18n-timezone-olson",
    "i18n-timezone-names",
    "i18n-timezone-vzone",
    "i18n-timezone-meta",
    "i18n-translit-compound",
    "i18n-translit-builtin",
    "i18n-translit-rbt",
    "i18n-translit-matcher",
    "i18n-translit-registry",
    "i18n-translit-capi",
}

M.IO_ATOMS = { "io-core", "io-printf", "io-scanf" }

function M.resolve_inputs(ctx)
    if ctx.mode and ctx.mode ~= "source" then return nil end
    local recipe = ctx.use("plugins/recipe")
    return recipe.resolve_inputs(ctx)
end

function M.major_version(ver)
    local maj = tostring(ver or "76.1"):match("^(%d+)")
    return maj or "76"
end

function M.common_defines(ctx, component, prof)
    local defs = {
        "U_ATTRIBUTE_DEPRECATED=",
        "U_STATIC_IMPLEMENTATION=1",
    }
    local isShared = ctx.active_features and ctx.active_features.shared == true
    if isShared then
        defs = { "U_ATTRIBUTE_DEPRECATED=" }
    end
    if component == "common" then
        defs[#defs + 1] = "U_COMMON_IMPLEMENTATION=1"
    elseif component == "i18n" then
        defs[#defs + 1] = "U_I18N_IMPLEMENTATION=1"
    elseif component == "io" then
        defs[#defs + 1] = "U_IO_IMPLEMENTATION=1"
    elseif component == "layoutex" then
        defs[#defs + 1] = "U_LAYOUTEX_IMPLEMENTATION=1"
    elseif component == "stubdata" then
        defs[#defs + 1] = "U_COMMON_IMPLEMENTATION=1"
    end
    if ctx.active_features and ctx.active_features["no-renaming"] then
        defs[#defs + 1] = "U_DISABLE_RENAMING=1"
    end
    if ctx.active_features and ctx.active_features["no-draft"] then
        defs[#defs + 1] = "U_HIDE_DRAFT_API=1"
    end
    if prof.os ~= "windows" then
        defs[#defs + 1] = "_REENTRANT"
        defs[#defs + 1] = "U_HAVE_ELF_H=1"
    else
        defs[#defs + 1] = "WIN32"
        defs[#defs + 1] = "_CRT_SECURE_NO_DEPRECATE"
    end
    return defs
end

function M.atom_sources(atom_name)
    local out = {}
    for rel, a in pairs(M.SOURCE_MAP) do
        if a == atom_name then out[#out + 1] = rel end
    end
    table.sort(out)
    return out
end

function M.export_lib_metadata(ctx, atomic, prof, opts)
    local isShared = opts.shared == true
    local ver = tostring(opts.version or ctx.version or "76.1")
    local maj = M.major_version(ver)
    local names = atomic.shared_lib_names(opts.lib_name, ver, maj, prof.os)
    ctx.fs.mkdirs(util.join(ctx.prefix, "include"))
    local loc = isShared and ((prof.os == "windows") and ("bin/" .. names.real) or ("lib/" .. names.real))
        or ("lib/" .. names.static)
    atomic.write_cmake_config({
        prefix = ctx.prefix,
        package = opts.cmake_package,
        target = opts.cmake_target,
        alias = opts.cmake_alias,
        version = ver,
        kind = isShared and "SHARED" or "STATIC",
        location = loc,
        soname = isShared and names.soname or nil,
        find_deps = opts.find_deps,
        link_libraries = opts.link_libraries,
        artifact_key = ctx.key,
    })
    atomic.write_pc({
        prefix = ctx.prefix,
        name = opts.pc_name,
        description = opts.pc_description or opts.pc_name,
        version = ver,
        requires = opts.pc_requires,
        libs = { "-l" .. opts.lib_name },
        libs_private = (prof.os ~= "windows") and { "-lpthread", "-ldl", "-lm" } or {},
    })
    local incs = {}
    if opts.hdr_inc then incs[#incs + 1] = opts.hdr_inc end
    return {
        includes = incs,
        libdirs = { util.join(ctx.prefix, "lib") },
        libs = { opts.lib_name },
        linkage = isShared and "shared" or "static",
        cmake_dirs = { util.join(ctx.prefix, "lib", "cmake", opts.cmake_package) },
        pkgconfig_dirs = { util.join(ctx.prefix, "lib", "pkgconfig") },
    }
end

function M.build_atom(cfg)
    return function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = ctx.active_features and ctx.active_features.shared == true

        local src = recipe.acquire_source(ctx)
        local hdrDep = assert(ctx.dep("ports/icu4c--unicode-org/headers"), "missing ports/icu4c--unicode-org/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local relList = cfg.sources or M.atom_sources(cfg.atom)
        local sources = {}
        for _, rel in ipairs(relList) do
            local p = util.join(src, rel)
            if ctx.fs.isfile(p) then sources[#sources + 1] = p end
        end
        -- Handle version-specific atoms (e.g. messageformat2 added in 76.1, absent in 72.1):
        -- emit a valid empty stub TU so thin assembly remains version-agnostic without breaking!
        if #sources == 0 then
            local stub = util.join(ctx.work_dir, "icu_empty_" .. cfg.lib_name .. ".cpp")
            ctx.fs.write(stub, "namespace { int gcpkg_icu_empty_unit_" .. cfg.lib_name .. "() { return 0; } }\n")
            sources = { stub }
        end

        local incDirs = {
            hdrInc,
            util.join(src, "common"),
            util.join(src, "i18n"),
            util.join(src, "io"),
            util.join(src, "layoutex"),
        }
        local compileOpts = (prof.os == "windows") and { "/std:c++17" } or { "-std=c++17", "-fvisibility=default" }
        local linkLibs = (prof.os ~= "windows") and { "pthread", "dl", "m" } or {}
        local ver = tostring(ctx.version or "76.1")
        local maj = M.major_version(ver)

        atomic.build_atomic_lib(ctx, {
            lib_name = cfg.lib_name,
            sources = sources,
            include_dirs = incDirs,
            defines = M.common_defines(ctx, cfg.component, prof),
            compile_options = compileOpts,
            link_libraries = linkLibs,
            shared = isShared,
            version = ver,
            soversion = maj,
            languages = "CXX",
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return M.export_lib_metadata(ctx, atomic, prof, {
            lib_name = cfg.lib_name,
            cmake_package = cfg.cmake_package,
            cmake_target = cfg.cmake_target,
            pc_name = cfg.pc_name,
            pc_description = cfg.description,
            version = ver,
            shared = isShared,
            hdr_inc = hdrInc,
        })
    end
end

function M.assemble_component(cfg)
    return function(ctx)
        local recipe = ctx.use("plugins/recipe")
        local tc = ctx.use("plugins/toolchain/c-toolchain")
        local atomic = recipe.atomic
        local prof = tc.target_profile(ctx.target_facts)
        local isShared = not (ctx.active_features and ctx.active_features.static == true)

        local hdrDep = assert(ctx.dep("ports/icu4c--unicode-org/headers"), "missing ports/icu4c--unicode-org/headers")
        local hdrInc = (hdrDep.includes and hdrDep.includes[1]) or util.join(hdrDep.prefix, "include")

        local archives = {}
        for _, atom in ipairs(cfg.atoms) do
            local pid = "ports/icu4c--unicode-org/" .. atom
            local libstem = "icu_" .. atom:gsub("%-", "_")
            local d = assert(ctx.dep(pid), "missing atomic dependency " .. pid)
            archives[#archives + 1] = assert(atomic.find_dep_lib(d, { libstem }, { static_only = true }),
                "missing static archive for " .. pid)
        end

        local linkLibs = {}
        for _, depSpec in ipairs(cfg.link_deps or {}) do
            local d = assert(ctx.dep(depSpec.id), "missing runtime dependency " .. depSpec.id)
            local lp = atomic.find_dep_lib(d, { depSpec.lib })
            if lp then linkLibs[#linkLibs + 1] = lp end
        end
        if prof.os ~= "windows" then
            linkLibs[#linkLibs + 1] = "pthread"
            linkLibs[#linkLibs + 1] = "dl"
            linkLibs[#linkLibs + 1] = "m"
        end

        local ver = tostring(ctx.version or "76.1")
        local maj = M.major_version(ver)
        atomic.assemble_library(ctx, {
            lib_name = cfg.lib_name,
            atom_archives = archives,
            shared = isShared,
            version = ver,
            soversion = maj,
            languages = "CXX",
            link_libraries = linkLibs,
            cmake_defines = (isShared and prof.os == "windows") and { CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS = "ON" } or nil,
        })

        return M.export_lib_metadata(ctx, atomic, prof, {
            lib_name = cfg.lib_name,
            cmake_package = cfg.cmake_package,
            cmake_target = cfg.cmake_target,
            pc_name = cfg.pc_name,
            pc_description = cfg.description,
            version = ver,
            shared = isShared,
            hdr_inc = hdrInc,
        })
    end
end

return M
