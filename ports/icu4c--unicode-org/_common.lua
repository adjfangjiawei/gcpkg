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
    ["common/brkeng.cpp"] = "uc-brkiter-1",
    ["common/brkiter.cpp"] = "uc-brkiter-1",
    ["common/dictbe.cpp"] = "uc-brkiter-1",
    ["common/dictionarydata.cpp"] = "uc-brkiter-1",
    ["common/filteredbrk.cpp"] = "uc-brkiter-1",
    ["common/lstmbe.cpp"] = "uc-brkiter-2",
    ["common/mlbe.cpp"] = "uc-brkiter-2",
    ["common/rbbi.cpp"] = "uc-brkiter-2",
    ["common/rbbi_cache.cpp"] = "uc-brkiter-2",
    ["common/rbbidata.cpp"] = "uc-brkiter-2",
    ["common/rbbinode.cpp"] = "uc-brkiter-3",
    ["common/rbbirb.cpp"] = "uc-brkiter-3",
    ["common/rbbiscan.cpp"] = "uc-brkiter-3",
    ["common/rbbisetb.cpp"] = "uc-brkiter-3",
    ["common/rbbistbl.cpp"] = "uc-brkiter-3",
    ["common/rbbitblb.cpp"] = "uc-brkiter-4",
    ["common/ubrk.cpp"] = "uc-brkiter-4",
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
    ["common/localebuilder.cpp"] = "uc-locale-1",
    ["common/localematcher.cpp"] = "uc-locale-1",
    ["common/localeprioritylist.cpp"] = "uc-locale-1",
    ["common/locavailable.cpp"] = "uc-locale-1",
    ["common/locbased.cpp"] = "uc-locale-1",
    ["common/locdispnames.cpp"] = "uc-locale-2",
    ["common/locdistance.cpp"] = "uc-locale-2",
    ["common/locdspnm.cpp"] = "uc-locale-2",
    ["common/locid.cpp"] = "uc-locale-2",
    ["common/loclikely.cpp"] = "uc-locale-2",
    ["common/loclikelysubtags.cpp"] = "uc-locale-3",
    ["common/locmap.cpp"] = "uc-locale-3",
    ["common/locresdata.cpp"] = "uc-locale-3",
    ["common/locutil.cpp"] = "uc-locale-3",
    ["common/lsr.cpp"] = "uc-locale-3",
    ["common/uloc.cpp"] = "uc-locale-4",
    ["common/uloc_keytype.cpp"] = "uc-locale-4",
    ["common/uloc_tag.cpp"] = "uc-locale-4",
    ["common/ulocale.cpp"] = "uc-locale-4",
    ["common/ulocbuilder.cpp"] = "uc-locale-4",
    ["common/cmemory.cpp"] = "uc-memory",
    ["common/sharedobject.cpp"] = "uc-memory",
    ["common/ucln_cmn.cpp"] = "uc-memory",
    ["common/uinit.cpp"] = "uc-memory",
    ["common/uobject.cpp"] = "uc-memory",
    ["common/caniter.cpp"] = "uc-norm-1",
    ["common/filterednormalizer2.cpp"] = "uc-norm-1",
    ["common/loadednormalizer2impl.cpp"] = "uc-norm-1",
    ["common/normalizer2.cpp"] = "uc-norm-1",
    ["common/normalizer2impl.cpp"] = "uc-norm-1",
    ["common/normlzr.cpp"] = "uc-norm-2",
    ["common/unorm.cpp"] = "uc-norm-2",
    ["common/unormcmp.cpp"] = "uc-norm-2",
    ["common/putil.cpp"] = "uc-platform",
    ["common/umapfile.cpp"] = "uc-platform",
    ["common/umutex.cpp"] = "uc-platform",
    ["common/utrace.cpp"] = "uc-platform",
    ["common/wintz.cpp"] = "uc-platform",
    ["common/messagepattern.cpp"] = "uc-resbund-1",
    ["common/resbund.cpp"] = "uc-resbund-1",
    ["common/resbund_cnv.cpp"] = "uc-resbund-1",
    ["common/resource.cpp"] = "uc-resbund-1",
    ["common/restrace.cpp"] = "uc-resbund-1",
    ["common/ucat.cpp"] = "uc-resbund-2",
    ["common/ucurr.cpp"] = "uc-resbund-2",
    ["common/ures_cnv.cpp"] = "uc-resbund-2",
    ["common/uresbund.cpp"] = "uc-resbund-2",
    ["common/uresdata.cpp"] = "uc-resbund-2",
    ["common/edits.cpp"] = "uc-schriter",
    ["common/parsepos.cpp"] = "uc-schriter",
    ["common/ruleiter.cpp"] = "uc-schriter",
    ["common/schriter.cpp"] = "uc-schriter",
    ["common/simpleformatter.cpp"] = "uc-schriter",
    ["common/serv.cpp"] = "uc-serv-1",
    ["common/servlk.cpp"] = "uc-serv-1",
    ["common/servlkf.cpp"] = "uc-serv-1",
    ["common/servls.cpp"] = "uc-serv-1",
    ["common/servnotf.cpp"] = "uc-serv-1",
    ["common/servrbf.cpp"] = "uc-serv-2",
    ["common/servslkf.cpp"] = "uc-serv-2",
    ["common/bytestrie.cpp"] = "uc-trie-1",
    ["common/bytestriebuilder.cpp"] = "uc-trie-1",
    ["common/bytestrieiterator.cpp"] = "uc-trie-1",
    ["common/stringtriebuilder.cpp"] = "uc-trie-1",
    ["common/ucharstrie.cpp"] = "uc-trie-1",
    ["common/ucharstriebuilder.cpp"] = "uc-trie-2",
    ["common/ucharstrieiterator.cpp"] = "uc-trie-2",
    ["common/ucptrie.cpp"] = "uc-trie-2",
    ["common/umutablecptrie.cpp"] = "uc-trie-2",
    ["common/utrie.cpp"] = "uc-trie-2",
    ["common/utrie2.cpp"] = "uc-trie-3",
    ["common/utrie2_builder.cpp"] = "uc-trie-3",
    ["common/utrie_swap.cpp"] = "uc-trie-3",
    ["common/ubidi.cpp"] = "uc-ubidi",
    ["common/ubidi_props.cpp"] = "uc-ubidi",
    ["common/ubidiln.cpp"] = "uc-ubidi",
    ["common/ubiditransform.cpp"] = "uc-ubidi",
    ["common/ubidiwrt.cpp"] = "uc-ubidi",
    ["common/ucase.cpp"] = "uc-ucase",
    ["common/ucasemap.cpp"] = "uc-ucase",
    ["common/ucasemap_titlecase_brkiter.cpp"] = "uc-ucase",
    ["common/ucnv.cpp"] = "uc-ucnv-1",
    ["common/ucnv2022.cpp"] = "uc-ucnv-1",
    ["common/ucnv_bld.cpp"] = "uc-ucnv-1",
    ["common/ucnv_cb.cpp"] = "uc-ucnv-1",
    ["common/ucnv_cnv.cpp"] = "uc-ucnv-1",
    ["common/ucnv_ct.cpp"] = "uc-ucnv-2",
    ["common/ucnv_err.cpp"] = "uc-ucnv-2",
    ["common/ucnv_ext.cpp"] = "uc-ucnv-2",
    ["common/ucnv_io.cpp"] = "uc-ucnv-2",
    ["common/ucnv_lmb.cpp"] = "uc-ucnv-2",
    ["common/ucnv_set.cpp"] = "uc-ucnv-3",
    ["common/ucnv_u16.cpp"] = "uc-ucnv-3",
    ["common/ucnv_u32.cpp"] = "uc-ucnv-3",
    ["common/ucnv_u7.cpp"] = "uc-ucnv-3",
    ["common/ucnv_u8.cpp"] = "uc-ucnv-3",
    ["common/ucnvbocu.cpp"] = "uc-ucnv-4",
    ["common/ucnvdisp.cpp"] = "uc-ucnv-4",
    ["common/ucnvhz.cpp"] = "uc-ucnv-4",
    ["common/ucnvisci.cpp"] = "uc-ucnv-4",
    ["common/ucnvlat1.cpp"] = "uc-ucnv-4",
    ["common/ucnvmbcs.cpp"] = "uc-ucnv-5",
    ["common/ucnvscsu.cpp"] = "uc-ucnv-5",
    ["common/ucnvsel.cpp"] = "uc-ucnv-5",
    ["common/ucmndata.cpp"] = "uc-udata",
    ["common/ucol_swp.cpp"] = "uc-udata",
    ["common/udata.cpp"] = "uc-udata",
    ["common/udatamem.cpp"] = "uc-udata",
    ["common/udataswp.cpp"] = "uc-udata",
    ["common/bmpset.cpp"] = "uc-uniset-1",
    ["common/static_unicode_sets.cpp"] = "uc-uniset-1",
    ["common/unifilt.cpp"] = "uc-uniset-1",
    ["common/unifunct.cpp"] = "uc-uniset-1",
    ["common/uniset.cpp"] = "uc-uniset-1",
    ["common/uniset_closure.cpp"] = "uc-uniset-2",
    ["common/uniset_props.cpp"] = "uc-uniset-2",
    ["common/unisetspan.cpp"] = "uc-uniset-2",
    ["common/uset.cpp"] = "uc-uniset-2",
    ["common/uset_props.cpp"] = "uc-uniset-2",
    ["common/usetiter.cpp"] = "uc-uniset-3",
    ["common/unistr.cpp"] = "uc-unistr-1",
    ["common/unistr_case.cpp"] = "uc-unistr-1",
    ["common/unistr_case_locale.cpp"] = "uc-unistr-1",
    ["common/unistr_cnv.cpp"] = "uc-unistr-1",
    ["common/unistr_props.cpp"] = "uc-unistr-1",
    ["common/unistr_titlecase_brkiter.cpp"] = "uc-unistr-2",
    ["common/ustrtrns.cpp"] = "uc-unistr-2",
    ["common/characterproperties.cpp"] = "uc-uprops-1",
    ["common/emojiprops.cpp"] = "uc-uprops-1",
    ["common/patternprops.cpp"] = "uc-uprops-1",
    ["common/propname.cpp"] = "uc-uprops-1",
    ["common/propsvec.cpp"] = "uc-uprops-1",
    ["common/uchar.cpp"] = "uc-uprops-2",
    ["common/unames.cpp"] = "uc-uprops-2",
    ["common/uprops.cpp"] = "uc-uprops-2",
    ["common/util_props.cpp"] = "uc-uprops-2",
    ["common/usc_impl.cpp"] = "uc-uscript",
    ["common/uscript.cpp"] = "uc-uscript",
    ["common/uscript_props.cpp"] = "uc-uscript",
    ["common/ushape.cpp"] = "uc-uscript",
    ["common/dtintrv.cpp"] = "uc-ustring-1",
    ["common/pluralmap.cpp"] = "uc-ustring-1",
    ["common/ustr_cnv.cpp"] = "uc-ustring-1",
    ["common/ustr_titlecase_brkiter.cpp"] = "uc-ustring-1",
    ["common/ustr_wcs.cpp"] = "uc-ustring-1",
    ["common/ustrcase.cpp"] = "uc-ustring-2",
    ["common/ustrcase_locale.cpp"] = "uc-ustring-2",
    ["common/ustrenum.cpp"] = "uc-ustring-2",
    ["common/ustrfmt.cpp"] = "uc-ustring-2",
    ["common/ustring.cpp"] = "uc-ustring-2",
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
    ["i18n/buddhcal.cpp"] = "i18n-calendar-intl-1",
    ["i18n/chnsecal.cpp"] = "i18n-calendar-intl-1",
    ["i18n/coptccal.cpp"] = "i18n-calendar-intl-1",
    ["i18n/dangical.cpp"] = "i18n-calendar-intl-1",
    ["i18n/ethpccal.cpp"] = "i18n-calendar-intl-1",
    ["i18n/gregocal.cpp"] = "i18n-calendar-intl-2",
    ["i18n/gregoimp.cpp"] = "i18n-calendar-intl-2",
    ["i18n/hebrwcal.cpp"] = "i18n-calendar-intl-2",
    ["i18n/indiancal.cpp"] = "i18n-calendar-intl-2",
    ["i18n/islamcal.cpp"] = "i18n-calendar-intl-2",
    ["i18n/iso8601cal.cpp"] = "i18n-calendar-intl-3",
    ["i18n/japancal.cpp"] = "i18n-calendar-intl-3",
    ["i18n/persncal.cpp"] = "i18n-calendar-intl-3",
    ["i18n/taiwncal.cpp"] = "i18n-calendar-intl-3",
    ["i18n/alphaindex.cpp"] = "i18n-collation-1",
    ["i18n/bocsu.cpp"] = "i18n-collation-1",
    ["i18n/coleitr.cpp"] = "i18n-collation-1",
    ["i18n/coll.cpp"] = "i18n-collation-1",
    ["i18n/collation.cpp"] = "i18n-collation-1",
    ["i18n/collationbuilder.cpp"] = "i18n-collation-2",
    ["i18n/collationcompare.cpp"] = "i18n-collation-2",
    ["i18n/collationdata.cpp"] = "i18n-collation-2",
    ["i18n/collationdatabuilder.cpp"] = "i18n-collation-2",
    ["i18n/collationdatareader.cpp"] = "i18n-collation-2",
    ["i18n/collationdatawriter.cpp"] = "i18n-collation-3",
    ["i18n/collationfastlatin.cpp"] = "i18n-collation-3",
    ["i18n/collationfastlatinbuilder.cpp"] = "i18n-collation-3",
    ["i18n/collationfcd.cpp"] = "i18n-collation-3",
    ["i18n/collationiterator.cpp"] = "i18n-collation-3",
    ["i18n/collationkeys.cpp"] = "i18n-collation-4",
    ["i18n/collationroot.cpp"] = "i18n-collation-4",
    ["i18n/collationrootelements.cpp"] = "i18n-collation-4",
    ["i18n/collationruleparser.cpp"] = "i18n-collation-4",
    ["i18n/collationsets.cpp"] = "i18n-collation-4",
    ["i18n/collationsettings.cpp"] = "i18n-collation-5",
    ["i18n/collationtailoring.cpp"] = "i18n-collation-5",
    ["i18n/collationweights.cpp"] = "i18n-collation-5",
    ["i18n/rulebasedcollator.cpp"] = "i18n-collation-5",
    ["i18n/sortkey.cpp"] = "i18n-collation-5",
    ["i18n/ucol.cpp"] = "i18n-collation-6",
    ["i18n/ucol_res.cpp"] = "i18n-collation-6",
    ["i18n/ucol_sit.cpp"] = "i18n-collation-6",
    ["i18n/ucoleitr.cpp"] = "i18n-collation-6",
    ["i18n/uitercollationiterator.cpp"] = "i18n-collation-6",
    ["i18n/utf16collationiterator.cpp"] = "i18n-collation-7",
    ["i18n/utf8collationiterator.cpp"] = "i18n-collation-7",
    ["i18n/csdetect.cpp"] = "i18n-csdet-1",
    ["i18n/csmatch.cpp"] = "i18n-csdet-1",
    ["i18n/csr2022.cpp"] = "i18n-csdet-1",
    ["i18n/csrecog.cpp"] = "i18n-csdet-1",
    ["i18n/csrmbcs.cpp"] = "i18n-csdet-1",
    ["i18n/csrsbcs.cpp"] = "i18n-csdet-2",
    ["i18n/csrucode.cpp"] = "i18n-csdet-2",
    ["i18n/csrutf8.cpp"] = "i18n-csdet-2",
    ["i18n/inputext.cpp"] = "i18n-csdet-2",
    ["i18n/ucsdet.cpp"] = "i18n-csdet-2",
    ["i18n/curramt.cpp"] = "i18n-currency",
    ["i18n/currfmt.cpp"] = "i18n-currency",
    ["i18n/currpinf.cpp"] = "i18n-currency",
    ["i18n/currunit.cpp"] = "i18n-currency",
    ["i18n/datefmt.cpp"] = "i18n-datefmt-1",
    ["i18n/dayperiodrules.cpp"] = "i18n-datefmt-1",
    ["i18n/dtfmtsym.cpp"] = "i18n-datefmt-1",
    ["i18n/dtitvfmt.cpp"] = "i18n-datefmt-1",
    ["i18n/dtitvinf.cpp"] = "i18n-datefmt-1",
    ["i18n/dtptngen.cpp"] = "i18n-datefmt-2",
    ["i18n/reldatefmt.cpp"] = "i18n-datefmt-2",
    ["i18n/reldtfmt.cpp"] = "i18n-datefmt-2",
    ["i18n/smpdtfmt.cpp"] = "i18n-datefmt-2",
    ["i18n/smpdtfst.cpp"] = "i18n-datefmt-2",
    ["i18n/udat.cpp"] = "i18n-datefmt-3",
    ["i18n/udateintervalformat.cpp"] = "i18n-datefmt-3",
    ["i18n/udatpg.cpp"] = "i18n-datefmt-3",
    ["i18n/windtfmt.cpp"] = "i18n-datefmt-3",
    ["i18n/decContext.cpp"] = "i18n-decnumber",
    ["i18n/decNumber.cpp"] = "i18n-decnumber",
    ["i18n/double-conversion-bignum-dtoa.cpp"] = "i18n-double-conv-1",
    ["i18n/double-conversion-bignum.cpp"] = "i18n-double-conv-1",
    ["i18n/double-conversion-cached-powers.cpp"] = "i18n-double-conv-1",
    ["i18n/double-conversion-double-to-string.cpp"] = "i18n-double-conv-1",
    ["i18n/double-conversion-fast-dtoa.cpp"] = "i18n-double-conv-1",
    ["i18n/double-conversion-string-to-double.cpp"] = "i18n-double-conv-2",
    ["i18n/double-conversion-strtod.cpp"] = "i18n-double-conv-2",
    ["i18n/displayoptions.cpp"] = "i18n-format-base-1",
    ["i18n/fmtable.cpp"] = "i18n-format-base-1",
    ["i18n/fmtable_cnv.cpp"] = "i18n-format-base-1",
    ["i18n/format.cpp"] = "i18n-format-base-1",
    ["i18n/formatted_string_builder.cpp"] = "i18n-format-base-1",
    ["i18n/formattedval_iterimpl.cpp"] = "i18n-format-base-2",
    ["i18n/formattedval_sbimpl.cpp"] = "i18n-format-base-2",
    ["i18n/formattedvalue.cpp"] = "i18n-format-base-2",
    ["i18n/fphdlimp.cpp"] = "i18n-format-base-2",
    ["i18n/fpositer.cpp"] = "i18n-format-base-2",
    ["i18n/string_segment.cpp"] = "i18n-format-base-3",
    ["i18n/ufieldpositer.cpp"] = "i18n-format-base-3",
    ["i18n/listformatter.cpp"] = "i18n-listfmt",
    ["i18n/ulistformatter.cpp"] = "i18n-listfmt",
    ["i18n/measfmt.cpp"] = "i18n-measure-1",
    ["i18n/measunit.cpp"] = "i18n-measure-1",
    ["i18n/measunit_extra.cpp"] = "i18n-measure-1",
    ["i18n/measure.cpp"] = "i18n-measure-1",
    ["i18n/quantityformatter.cpp"] = "i18n-measure-1",
    ["i18n/tmunit.cpp"] = "i18n-measure-2",
    ["i18n/tmutamt.cpp"] = "i18n-measure-2",
    ["i18n/tmutfmt.cpp"] = "i18n-measure-2",
    ["i18n/units_complexconverter.cpp"] = "i18n-measure-2",
    ["i18n/units_converter.cpp"] = "i18n-measure-2",
    ["i18n/units_data.cpp"] = "i18n-measure-3",
    ["i18n/units_router.cpp"] = "i18n-measure-3",
    ["i18n/zrule.cpp"] = "i18n-misc",
    ["i18n/msgfmt.cpp"] = "i18n-msgfmt",
    ["i18n/umsg.cpp"] = "i18n-msgfmt",
    ["i18n/messageformat2.cpp"] = "i18n-msgfmt2-1",
    ["i18n/messageformat2_arguments.cpp"] = "i18n-msgfmt2-1",
    ["i18n/messageformat2_checker.cpp"] = "i18n-msgfmt2-1",
    ["i18n/messageformat2_data_model.cpp"] = "i18n-msgfmt2-1",
    ["i18n/messageformat2_errors.cpp"] = "i18n-msgfmt2-1",
    ["i18n/messageformat2_evaluation.cpp"] = "i18n-msgfmt2-2",
    ["i18n/messageformat2_formattable.cpp"] = "i18n-msgfmt2-2",
    ["i18n/messageformat2_formatter.cpp"] = "i18n-msgfmt2-2",
    ["i18n/messageformat2_function_registry.cpp"] = "i18n-msgfmt2-2",
    ["i18n/messageformat2_parser.cpp"] = "i18n-msgfmt2-2",
    ["i18n/messageformat2_serializer.cpp"] = "i18n-msgfmt2-3",
    ["i18n/number_affixutils.cpp"] = "i18n-number-core-1",
    ["i18n/number_asformat.cpp"] = "i18n-number-core-1",
    ["i18n/number_capi.cpp"] = "i18n-number-core-1",
    ["i18n/number_compact.cpp"] = "i18n-number-core-1",
    ["i18n/number_currencysymbols.cpp"] = "i18n-number-core-1",
    ["i18n/number_decimalquantity.cpp"] = "i18n-number-core-2",
    ["i18n/number_decimfmtprops.cpp"] = "i18n-number-core-2",
    ["i18n/number_fluent.cpp"] = "i18n-number-core-2",
    ["i18n/number_formatimpl.cpp"] = "i18n-number-core-2",
    ["i18n/number_grouping.cpp"] = "i18n-number-core-2",
    ["i18n/number_integerwidth.cpp"] = "i18n-number-core-3",
    ["i18n/number_longnames.cpp"] = "i18n-number-core-3",
    ["i18n/number_mapper.cpp"] = "i18n-number-core-3",
    ["i18n/number_modifiers.cpp"] = "i18n-number-core-3",
    ["i18n/number_multiplier.cpp"] = "i18n-number-core-3",
    ["i18n/number_notation.cpp"] = "i18n-number-core-4",
    ["i18n/number_output.cpp"] = "i18n-number-core-4",
    ["i18n/number_padding.cpp"] = "i18n-number-core-4",
    ["i18n/number_patternmodifier.cpp"] = "i18n-number-core-4",
    ["i18n/number_patternstring.cpp"] = "i18n-number-core-4",
    ["i18n/number_rounding.cpp"] = "i18n-number-core-5",
    ["i18n/number_scientific.cpp"] = "i18n-number-core-5",
    ["i18n/number_simple.cpp"] = "i18n-number-core-5",
    ["i18n/number_skeletons.cpp"] = "i18n-number-core-5",
    ["i18n/number_symbolswrapper.cpp"] = "i18n-number-core-5",
    ["i18n/number_usageprefs.cpp"] = "i18n-number-core-6",
    ["i18n/number_utils.cpp"] = "i18n-number-core-6",
    ["i18n/numparse_affixes.cpp"] = "i18n-numparse-1",
    ["i18n/numparse_compositions.cpp"] = "i18n-numparse-1",
    ["i18n/numparse_currency.cpp"] = "i18n-numparse-1",
    ["i18n/numparse_decimal.cpp"] = "i18n-numparse-1",
    ["i18n/numparse_impl.cpp"] = "i18n-numparse-1",
    ["i18n/numparse_parsednumber.cpp"] = "i18n-numparse-2",
    ["i18n/numparse_scientific.cpp"] = "i18n-numparse-2",
    ["i18n/numparse_symbols.cpp"] = "i18n-numparse-2",
    ["i18n/numparse_validators.cpp"] = "i18n-numparse-2",
    ["i18n/compactdecimalformat.cpp"] = "i18n-numrange-1",
    ["i18n/dcfmtsym.cpp"] = "i18n-numrange-1",
    ["i18n/decimfmt.cpp"] = "i18n-numrange-1",
    ["i18n/numfmt.cpp"] = "i18n-numrange-1",
    ["i18n/numrange_capi.cpp"] = "i18n-numrange-1",
    ["i18n/numrange_fluent.cpp"] = "i18n-numrange-2",
    ["i18n/numrange_impl.cpp"] = "i18n-numrange-2",
    ["i18n/numsys.cpp"] = "i18n-numrange-2",
    ["i18n/scientificnumberformatter.cpp"] = "i18n-numrange-2",
    ["i18n/unum.cpp"] = "i18n-numrange-2",
    ["i18n/unumsys.cpp"] = "i18n-numrange-3",
    ["i18n/winnmfmt.cpp"] = "i18n-numrange-3",
    ["i18n/choicfmt.cpp"] = "i18n-plural-1",
    ["i18n/gender.cpp"] = "i18n-plural-1",
    ["i18n/pluralranges.cpp"] = "i18n-plural-1",
    ["i18n/plurfmt.cpp"] = "i18n-plural-1",
    ["i18n/plurrule.cpp"] = "i18n-plural-1",
    ["i18n/selfmt.cpp"] = "i18n-plural-2",
    ["i18n/standardplural.cpp"] = "i18n-plural-2",
    ["i18n/upluralrules.cpp"] = "i18n-plural-2",
    ["i18n/nfrs.cpp"] = "i18n-rbnf",
    ["i18n/nfrule.cpp"] = "i18n-rbnf",
    ["i18n/nfsubs.cpp"] = "i18n-rbnf",
    ["i18n/rbnf.cpp"] = "i18n-rbnf",
    ["i18n/regexcmp.cpp"] = "i18n-regex-1",
    ["i18n/regeximp.cpp"] = "i18n-regex-1",
    ["i18n/regexst.cpp"] = "i18n-regex-1",
    ["i18n/regextxt.cpp"] = "i18n-regex-1",
    ["i18n/rematch.cpp"] = "i18n-regex-1",
    ["i18n/uregex.cpp"] = "i18n-regex-2",
    ["i18n/uregexc.cpp"] = "i18n-regex-2",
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
    ["i18n/basictz.cpp"] = "i18n-timezone-1",
    ["i18n/dtrule.cpp"] = "i18n-timezone-1",
    ["i18n/olsontz.cpp"] = "i18n-timezone-1",
    ["i18n/rbtz.cpp"] = "i18n-timezone-1",
    ["i18n/simpletz.cpp"] = "i18n-timezone-1",
    ["i18n/timezone.cpp"] = "i18n-timezone-2",
    ["i18n/tzfmt.cpp"] = "i18n-timezone-2",
    ["i18n/tzgnames.cpp"] = "i18n-timezone-2",
    ["i18n/tznames.cpp"] = "i18n-timezone-2",
    ["i18n/tznames_impl.cpp"] = "i18n-timezone-2",
    ["i18n/tzrule.cpp"] = "i18n-timezone-3",
    ["i18n/tztrans.cpp"] = "i18n-timezone-3",
    ["i18n/utmscale.cpp"] = "i18n-timezone-3",
    ["i18n/vtzone.cpp"] = "i18n-timezone-3",
    ["i18n/vzone.cpp"] = "i18n-timezone-3",
    ["i18n/wintzimpl.cpp"] = "i18n-timezone-4",
    ["i18n/zonemeta.cpp"] = "i18n-timezone-4",
    ["i18n/anytrans.cpp"] = "i18n-translit-1",
    ["i18n/brktrans.cpp"] = "i18n-translit-1",
    ["i18n/casetrn.cpp"] = "i18n-translit-1",
    ["i18n/cpdtrans.cpp"] = "i18n-translit-1",
    ["i18n/esctrn.cpp"] = "i18n-translit-1",
    ["i18n/funcrepl.cpp"] = "i18n-translit-2",
    ["i18n/name2uni.cpp"] = "i18n-translit-2",
    ["i18n/nortrans.cpp"] = "i18n-translit-2",
    ["i18n/nultrans.cpp"] = "i18n-translit-2",
    ["i18n/quant.cpp"] = "i18n-translit-2",
    ["i18n/rbt.cpp"] = "i18n-translit-3",
    ["i18n/rbt_data.cpp"] = "i18n-translit-3",
    ["i18n/rbt_pars.cpp"] = "i18n-translit-3",
    ["i18n/rbt_rule.cpp"] = "i18n-translit-3",
    ["i18n/rbt_set.cpp"] = "i18n-translit-3",
    ["i18n/remtrans.cpp"] = "i18n-translit-4",
    ["i18n/repattrn.cpp"] = "i18n-translit-4",
    ["i18n/strmatch.cpp"] = "i18n-translit-4",
    ["i18n/strrepl.cpp"] = "i18n-translit-4",
    ["i18n/titletrn.cpp"] = "i18n-translit-4",
    ["i18n/tolowtrn.cpp"] = "i18n-translit-5",
    ["i18n/toupptrn.cpp"] = "i18n-translit-5",
    ["i18n/translit.cpp"] = "i18n-translit-5",
    ["i18n/transreg.cpp"] = "i18n-translit-5",
    ["i18n/tridpars.cpp"] = "i18n-translit-5",
    ["i18n/unesctrn.cpp"] = "i18n-translit-6",
    ["i18n/uni2name.cpp"] = "i18n-translit-6",
    ["i18n/utrans.cpp"] = "i18n-translit-6",
    ["i18n/ztrans.cpp"] = "i18n-translit-6",
}

M.UC_ATOMS = {
    "uc-brkiter-1",
    "uc-brkiter-2",
    "uc-brkiter-3",
    "uc-brkiter-4",
    "uc-bytestream",
    "uc-containers",
    "uc-cstring",
    "uc-error",
    "uc-hash",
    "uc-idna",
    "uc-locale-1",
    "uc-locale-2",
    "uc-locale-3",
    "uc-locale-4",
    "uc-memory",
    "uc-norm-1",
    "uc-norm-2",
    "uc-platform",
    "uc-resbund-1",
    "uc-resbund-2",
    "uc-schriter",
    "uc-serv-1",
    "uc-serv-2",
    "uc-trie-1",
    "uc-trie-2",
    "uc-trie-3",
    "uc-ubidi",
    "uc-ucase",
    "uc-ucnv-1",
    "uc-ucnv-2",
    "uc-ucnv-3",
    "uc-ucnv-4",
    "uc-ucnv-5",
    "uc-udata",
    "uc-uniset-1",
    "uc-uniset-2",
    "uc-uniset-3",
    "uc-unistr-1",
    "uc-unistr-2",
    "uc-uprops-1",
    "uc-uprops-2",
    "uc-uscript",
    "uc-ustring-1",
    "uc-ustring-2",
    "uc-utf",
}

M.I18N_ATOMS = {
    "i18n-calendar-base",
    "i18n-calendar-intl-1",
    "i18n-calendar-intl-2",
    "i18n-calendar-intl-3",
    "i18n-collation-1",
    "i18n-collation-2",
    "i18n-collation-3",
    "i18n-collation-4",
    "i18n-collation-5",
    "i18n-collation-6",
    "i18n-collation-7",
    "i18n-csdet-1",
    "i18n-csdet-2",
    "i18n-currency",
    "i18n-datefmt-1",
    "i18n-datefmt-2",
    "i18n-datefmt-3",
    "i18n-decnumber",
    "i18n-double-conv-1",
    "i18n-double-conv-2",
    "i18n-format-base-1",
    "i18n-format-base-2",
    "i18n-format-base-3",
    "i18n-listfmt",
    "i18n-measure-1",
    "i18n-measure-2",
    "i18n-measure-3",
    "i18n-misc",
    "i18n-msgfmt",
    "i18n-msgfmt2-1",
    "i18n-msgfmt2-2",
    "i18n-msgfmt2-3",
    "i18n-number-core-1",
    "i18n-number-core-2",
    "i18n-number-core-3",
    "i18n-number-core-4",
    "i18n-number-core-5",
    "i18n-number-core-6",
    "i18n-numparse-1",
    "i18n-numparse-2",
    "i18n-numrange-1",
    "i18n-numrange-2",
    "i18n-numrange-3",
    "i18n-plural-1",
    "i18n-plural-2",
    "i18n-rbnf",
    "i18n-regex-1",
    "i18n-regex-2",
    "i18n-region",
    "i18n-search",
    "i18n-spoof",
    "i18n-timezone-1",
    "i18n-timezone-2",
    "i18n-timezone-3",
    "i18n-timezone-4",
    "i18n-translit-1",
    "i18n-translit-2",
    "i18n-translit-3",
    "i18n-translit-4",
    "i18n-translit-5",
    "i18n-translit-6",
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
