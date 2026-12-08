#include "Globals.h"

#include "IniHandler.h"
#include "CommandList.h"
#include "ResourceHash.h"
#include <algorithm>
#include <fstream>
#include <sstream>
#include <windows.h>
#include <unordered_set>
#include <pcre2.h>
#include <vector>
#include <set>
#include <string>
#include <string_view>
#include <charconv>
#include <cwctype>

struct Section {
	const wchar_t* section;
	bool prefix;
};
static Section CommandListSections[] = {
	{L"TextureOverride", true},
	{L"CommandList", true},
	{L"Constants", false},
	{L"Present", false},
	{L"ShaderOverride", true},
	{L"CustomShader", true},
	{L"ShaderRegex", true},
	{L"BuiltInCommandList", true},
	{L"BuiltInCustomShader", true},
	{L"ClearRenderTargetView", false},
	{L"ClearDepthStencilView", false},
	{L"ClearUnorderedAccessViewUint", false},
	{L"ClearUnorderedAccessViewFloat", false},
};
static Section RegularSections[] = {
	{L"Pool", true},
	{L"Resource", true},
	{L"Filter", true},
	{L"Key", true},
	{L"Include", true},
	{L"Preset", true},
	{L"Hunting", false},
	{L"Logging", false},
	{L"System", false},
	{L"Device", false},
	{L"Rendering", false},
	{L"Loader", false},
	{L"Profile", false},
	{L"Stereo", false},
	{L"ConvergenceMap", false},
};
static Section AllowLinesWithoutEquals[] = {
	{L"ShaderRegex", true},
	{L"Profile", false},
};

static bool whitelisted_duplicate_key(const wchar_t* section, const wchar_t* key)
{
	if (!_wcsnicmp(section, L"key", 3)) {
		if (!_wcsicmp(key, L"key") || !_wcsicmp(key, L"back") || !_wcsicmp(key, L"condition"))
			return true;
	}

	if (!_wcsicmp(section, L"include"))
		return true;

	return false;
}

static bool SectionInList(const wchar_t* section, Section section_list[], int list_size)
{
	size_t len;
	int i;

	for (i = 0; i < list_size; i++) {
		if (section_list[i].prefix) {
			len = wcslen(section_list[i].section);
			if (!_wcsnicmp(section, section_list[i].section, len))
				return true;
		}
		else {
			if (!_wcsicmp(section, section_list[i].section))
				return true;
		}
	}

	return false;
}

static bool IsCommandListSection(const wchar_t* section)
{
	return SectionInList(section, CommandListSections, ARRAYSIZE(CommandListSections));
}

static bool IsRegularSection(const wchar_t* section)
{
	return SectionInList(section, RegularSections, ARRAYSIZE(RegularSections));
}

static bool DoesSectionAllowLinesWithoutEquals(const wchar_t* section)
{
	return SectionInList(section, AllowLinesWithoutEquals, ARRAYSIZE(AllowLinesWithoutEquals))
		|| IsCommandListSection(section);
}

static const wchar_t* SectionPrefixFromList(const wchar_t* section, Section section_list[], int list_size)
{
	size_t len;
	int i;

	for (i = 0; i < list_size; i++) {
		if (section_list[i].prefix) {
			len = wcslen(section_list[i].section);
			if (!_wcsnicmp(section, section_list[i].section, len))
				return section_list[i].section;
		}
	}

	return nullptr;
}

static const wchar_t* SectionPrefix(const wchar_t* section)
{
	const wchar_t* ret;

	ret = SectionPrefixFromList(section, CommandListSections, ARRAYSIZE(CommandListSections));
	if (!ret)
		ret = SectionPrefixFromList(section, RegularSections, ARRAYSIZE(RegularSections));
	return ret;
}

static IniSections::iterator prefix_upper_bound(IniSections& sections, const std::wstring& prefix)
{
	IniSections::iterator i;

	for (i = sections.lower_bound(prefix); i != sections.end(); i++) {
		if (_wcsnicmp(i->first.c_str(), prefix.c_str(), prefix.length()) > 0)
			return i;
	}

	return sections.end();
}

inline wchar_t ascii_tolower(wchar_t c)
{
	return (c >= L'A' && c <= L'Z') ? c + (L'a' - L'A') : c;
}

static bool get_namespaced_section_name(const std::wstring* section, const std::wstring* ini_namespace, std::wstring* ret)
{
	const wchar_t* section_prefix = SectionPrefix(section->c_str());
	if (!section_prefix)
		return false;

	*ret = std::wstring(section_prefix) + std::wstring(L"\\") + *ini_namespace +
		std::wstring(L"\\") + section->substr(wcslen(section_prefix));
	return true;
}

bool get_namespaced_section_name_lower(const std::wstring* section, const std::wstring* ini_namespace, std::wstring* ret)
{
	bool rc;

	rc = get_namespaced_section_name(section, ini_namespace, ret);
	if (rc)
		std::transform(ret->begin(), ret->end(), ret->begin(), ::towlower);
	return rc;
}

std::wstring get_namespaced_var_name_lower(const std::wstring& low_name, const std::wstring* ini_namespace)
{
	std::wstring ret = L"$\\" + *ini_namespace + L'\\';
	auto namespace_begin = ret.begin() + 2;  // Skip "$\\"
	std::transform(namespace_begin, namespace_begin + ini_namespace->size(), namespace_begin, ::towlower);
	ret.append(low_name, 1, std::wstring::npos);
	return ret;
}

static bool _get_section_namespace(IniSections* custom_ini_sections, const wchar_t* section, std::wstring* ret)
{
	try {
		*ret = custom_ini_sections->at(std::wstring(section)).ini_namespace;
	}
	catch (std::out_of_range) {
		return false;
	}
	return (!ret->empty());
}

bool get_section_namespace(Globals& G, const wchar_t* section, std::wstring* ret)
{
	return _get_section_namespace(&G.ini_sections, section, ret);
}

static bool _get_section_path(IniSections* custom_ini_sections, const wchar_t* section, std::wstring* ret)
{
	IniSection* entry;

	try {
		entry = &custom_ini_sections->at(std::wstring(section));
	}
	catch (std::out_of_range) {
		return false;
	}

	if (entry->ini_path.empty())
		*ret = entry->ini_namespace;
	else
		*ret = entry->ini_path;

	return (!ret->empty());
}

static size_t get_section_namespace_endpos(Globals& G, const wchar_t* section)
{
	const wchar_t* section_prefix;
	std::wstring ini_namespace;

	section_prefix = SectionPrefix(section);
	if (!section_prefix)
		return 0;

	if (!get_section_namespace(G, section, &ini_namespace))
		return wcslen(section_prefix);

	return wcslen(section_prefix) + ini_namespace.length() + 2;
}

static bool _get_namespaced_section_path(IniSections* custom_ini_sections, const wchar_t* section, std::wstring* ret)
{
	std::wstring::size_type pos;

	if (!_get_section_path(custom_ini_sections, section, ret))
		return false;

	pos = ret->rfind(L"\\");
	if (pos != ret->npos)
		ret->resize(pos + 1);
	else
		*ret = L"";
	return true;
}

static void ParseIniSectionLine(Globals& G, std::wstring* wline, std::wstring* section,
	int* warn_duplicates, bool* warn_lines_without_equals,
	IniSection** section_entry, const std::wstring* ini_namespace,
	const std::wstring* ini_path, const std::wstring& full_path, int line_index)
{
	bool allow_duplicate_sections = false;
	size_t first, last;
	bool namespaced_section = false;

	*warn_duplicates = 1;
	*warn_lines_without_equals = true;
	*section_entry = NULL;

	last = wline->find(L']');
	if (last == wline->npos)
		last = wline->length();

	first = wline->find_first_not_of(L" \t", 1);

	//In case line is "[ " or empty section name without closing bracket, in the original xxmi lib, it crash entirely. XXMI BUG

	if (first == wline->npos)
	{
		G.errored_lines.insert(ErroredLine{ full_path, line_index, wline->c_str(), L"CRASH LINE"});
		first = 0;
	}

	last = wline->find_last_not_of(L" \t", last - 1);
	*section = wline->substr(first, last - first + 1);

	if (!ini_namespace->empty()) {
		if (get_namespaced_section_name(section, ini_namespace, section)) {
			namespaced_section = true;
		}
		else {
			allow_duplicate_sections = true;
			*warn_duplicates = 2;
		}
	}

	// the behaviour of GetPrivateProfileString.
	std::pair<IniSections::iterator, bool> result = G.ini_sections.emplace(*section, IniSection{});

	if (!result.second && !allow_duplicate_sections) {
		//wprintf(L"[WARNING] Duplicate section found - [%ls]\n", section->c_str());

		//If duplicate section on known lib namespaces, that means user having multiple known libraries
		if (ini_namespace != nullptr)
		{
			auto item = G.known_lib_namespaces.find(*ini_namespace);
			if (item != G.known_lib_namespaces.end()) {

				//The current file that have same namespace and same section name & only if not added yet to avoid multiple warnings for same file
				auto dup_path1 = G.already_known_duplicate_lib_path.find(full_path);
				if (dup_path1 == G.already_known_duplicate_lib_path.end())
				{
					G.already_known_duplicate_lib_path.insert(full_path);
					G.errored_lines.insert(ErroredLine{
					full_path,
					line_index,
					wline->c_str(),
					L"DUPLICATE LIB:" + *ini_namespace
						});
				}
				

				//The already registered section & only if not added yet to avoid multiple warnings for same file
				auto dup_path2 = G.already_known_duplicate_lib_path.find(G.ini_sections[*section].full_path);
				if (dup_path2 == G.already_known_duplicate_lib_path.end())
				{
					G.already_known_duplicate_lib_path.insert(G.ini_sections[*section].full_path);
					G.errored_lines.insert(ErroredLine{
					G.ini_sections[*section].full_path,
					line_index,
					wline->c_str(),
					L"DUPLICATE LIB:" + *ini_namespace
						});
				}
			}
		}

		section->clear();
		return;
	}

	IniSection* entry = &result.first->second;
	*section_entry = entry;

	G.ini_sections[*section].full_path = full_path;

	if (namespaced_section) {
		entry->ini_namespace = *ini_namespace;
		if (*ini_path != *ini_namespace)
			entry->ini_path = *ini_path;
	}

	if (IsCommandListSection(section->c_str())) {
		if (*warn_duplicates == 1)
			*warn_duplicates = 0;
	}
	else if (!IsRegularSection(section->c_str())) {
		//wprintf(L"[WARNING] Unknown section type - [%ls] @ [%ls]\n", section->c_str(), ini_namespace->c_str());
	}

	if (DoesSectionAllowLinesWithoutEquals(section->c_str()))
		*warn_lines_without_equals = false;
}

bool check_include_condition(Globals& G, std::wstring* val, const std::wstring* ini_namespace, const std::wstring& full_path, int line_index, const std::wstring& ini_line)
{
	CommandListExpression condition;
	std::wstring sbuf(*val);
	float ret;

	std::transform(sbuf.begin(), sbuf.end(), sbuf.begin(), ::towlower);

	//In case line is "condition = " or empty expression, in the original xxmi lib, it crash entirely. XXMI BUG

	if (sbuf.empty())
	{
		G.errored_lines.insert(ErroredLine{ full_path, line_index, ini_line, L"CRASH LINE" });
		return true;
	}

	if (!condition.parse(G, &sbuf, ini_namespace, NULL)) {
		//wprintf(L"[WARNING] Unable to parse include condition: %ls - [%ls]\n", val->c_str(), ini_namespace->c_str());
		return false;
	}

	if (!condition.static_evaluate(&ret)) {
		//wprintf(L"[WARNING] Include condition could not be statically evaluated: %ls - [%ls]\n", val->c_str(), ini_namespace->c_str());
		return false;
	}

	//if (!ret)
		//printf("        condition = false, skipping \"%S\"\n", ini_namespace->c_str());

	return !!ret;
}

static bool ParseIniPreamble(Globals& G, std::wstring* wline, std::wstring* ini_namespace, const std::wstring& full_path, int line_index)
{
	size_t first, last, delim;
	std::wstring key, val;

	//printf("      %S\n", wline->c_str());

	delim = wline->find(L"=");
	if (delim != wline->npos) {
		last = wline->find_last_not_of(L" \t", delim - 1);
		key = wline->substr(0, last + 1);
		first = wline->find_first_not_of(L" \t", delim + 1);
		if (first != wline->npos)
			val = wline->substr(first);

		if (!_wcsicmp(key.c_str(), L"condition")) {
			return check_include_condition(G, &val, ini_namespace, full_path, line_index, wline->c_str());
		}

		if (!_wcsicmp(key.c_str(), L"namespace")) {
			//printf("        Renaming namespace \"%S\" -> \"%S\"\n", ini_namespace->c_str(), val.c_str());
			*ini_namespace = val;
			G.global_tracked_namespaces.insert(val);
			return true;
		}
	}

	//wprintf(L"[WARNING] Entry outside of section: %ls - [%ls]\n", wline->c_str(), ini_namespace->c_str());
	return true;
}

static void ParseIniKeyValLine(Globals& G, std::wstring* wline, std::wstring* section,
	int warn_duplicates, bool warn_lines_without_equals,
	IniSection* section_entry, const std::wstring* ini_namespace, const std::wstring* full_path, int line_index)
{
	size_t first, last, delim;
	std::wstring key, val;
	bool inserted;

	if (section->empty() || section_entry == NULL) {
		//wprintf(L"[WARNING] Entry outside of section: %ls - [%ls]\n", wline->c_str(), ini_namespace->c_str());
		return;
	}

	delim = wline->find(L"=");
	if (delim != wline->npos) {
		last = wline->find_last_not_of(L" \t", delim - 1);
		key = wline->substr(0, last + 1);
		first = wline->find_first_not_of(L" \t", delim + 1);

		if (first != wline->npos)
			val = wline->substr(first);
		else {
			//wprintf(L"[WARNING] No value found for: \"%ls\" - [%ls] @ [%ls]\n", wline->c_str(), section->c_str(), ini_namespace->c_str());
			return;
		}

		if (warn_duplicates == 2) {
			section_entry->kv_map[key] = val;
		}
		else {
			inserted = section_entry->kv_map.emplace(key, val).second;
			if ((warn_duplicates == 1) && !inserted && !whitelisted_duplicate_key(section->c_str(), key.c_str())) {
				//wprintf(L"[WARNING] Duplicate key found: %ls - [%ls] @ [%ls]\n", wline->c_str(), section->c_str(), ini_namespace->c_str());
			}
		}
	}
	else {
		if (warn_lines_without_equals) {
			//wprintf(L"[WARNING] Malformed line: \"%ls\" - [%ls] @ [%ls]\n", wline->c_str(), section->c_str(), ini_namespace->c_str());
			return;
		}
	}

	section_entry->kv_vec.emplace_back(key, val, *wline, *ini_namespace, *full_path, line_index);
}

static bool TryUtf8ToWide(std::string_view utf8Text, std::wstring& wideText)
{
	wideText.clear();
	if (utf8Text.empty()) return true;

	int wideLength = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8Text.data(), (int)utf8Text.size(), nullptr, 0);
	if (wideLength == 0) return false;

	wideText.resize(wideLength);
	MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8Text.data(), (int)utf8Text.size(), wideText.data(), wideLength);
	return true;
}

static void ParseIniBuffer(Globals& G, const char* data, size_t size, const std::wstring* _ini_namespace, std::wstring& full_path)
{
	std::string_view content(data, size);
	size_t lineStart = 0;

	std::wstring wline, section, ini_path;

	IniSectionVector* section_vector = NULL;
	IniSection* section_entry = NULL;

	int warn_duplicates = 1;
	bool warn_lines_without_equals = true;
	std::wstring ini_namespace = _ini_namespace ? *_ini_namespace : L"";
	ini_path = ini_namespace;
	bool preamble = true;
	int line_index = 0;

	while (lineStart < content.size()) {
		// Cut out the next line without copying it
		size_t lineEnd = content.find('\n', lineStart);
		if (lineEnd == std::string_view::npos) lineEnd = content.size();

		std::string_view line = content.substr(lineStart, lineEnd - lineStart);
		lineStart = lineEnd + 1;

		struct LineIndexGuard {
			int& i;
			~LineIndexGuard() { ++i; }
		} guard{ line_index };

		// Skip lines with malformed UTF-8
		if (!TryUtf8ToWide(line, wline)) continue;

		size_t first = wline.find_first_not_of(L" \t\r\n");
		size_t last = wline.find_last_not_of(L" \t\r\n");

		if (first == wline.npos) continue;
		wline = wline.substr(first, last - first + 1);

		if (wline[0] == L';') {
			if (wline.size() >= 3 && wline[0] == L';' && wline[1] == L'-' && wline[2] == L';') {
				size_t pos = 3;
				while (pos < wline.size() && (wline[pos] == L' ' || wline[pos] == L'\t')) {
					++pos;
				}
				wline.erase(0, pos);
				if (wline.find_first_not_of(L" \t") == std::wstring::npos) continue;
			}
			else {
				continue;
			}
		}

		if (wline[0] == L'[') {
			preamble = false;
			ParseIniSectionLine(G, &wline, &section, &warn_duplicates, &warn_lines_without_equals,
				&section_entry, &ini_namespace, &ini_path, full_path, line_index);
			continue;
		}

		if (preamble) {
			if (!ParseIniPreamble(G, &wline, &ini_namespace, full_path, line_index))
				return;
			continue;
		}

		ParseIniKeyValLine(G, &wline, &section, warn_duplicates, warn_lines_without_equals,
			section_entry, &ini_namespace, &full_path, line_index);
	}
}

static void ParseNamespacedIniFile(Globals& G, const wchar_t* ini, const std::wstring* ini_namespace)
{
	// Open in binary mode to prevent CRLF to LF translation
	std::ifstream f(ini, std::ios::binary | std::ios::ate);
	if (!f) return;

	std::streamsize size = f.tellg();
	f.seekg(0, std::ios::beg);

	std::string buffer;
	buffer.resize(static_cast<size_t>(size));
	if (!f.read(&buffer[0], size)) return;

	// Remove UTF-8 BOM if present
	size_t offset = 0;
	if (size >= 3 && (unsigned char)buffer[0] == 0xEF &&
		(unsigned char)buffer[1] == 0xBB &&
		(unsigned char)buffer[2] == 0xBF) {
		offset = 3;
	}

	std::wstring full_path(ini);
	ParseIniBuffer(G, buffer.data() + offset, size - offset, ini_namespace, full_path);
}

static void ParseIniFile(Globals& G, const wchar_t* ini)
{
	G.ini_sections.clear();

	return ParseNamespacedIniFile(G, ini, NULL);
}

static pcre2_code* glob_to_regex(std::wstring& pattern)
{
	PCRE2_UCHAR* converted = NULL;
	PCRE2_SIZE blength = 0;
	pcre2_code* regex = NULL;
	std::string apattern(pattern.begin(), pattern.end());
	PCRE2_SIZE err_off;
	int err;

	if (pcre2_pattern_convert((PCRE2_SPTR)apattern.c_str(),
		apattern.length(), PCRE2_CONVERT_GLOB,
		&converted, &blength, NULL)) {
		//printf("Bad pattern: exclude_recursive=%S\n", pattern.c_str());
		return NULL;
	}

	regex = pcre2_compile(converted, blength, PCRE2_CASELESS, &err, &err_off, NULL);
	//if (!regex)
		//printf("exclude_recursive PCRE2 regex compilation failed");

	pcre2_converted_pattern_free(converted);
	return regex;
}

static std::vector<pcre2_code*> globbing_vector_to_regex(const std::vector<std::wstring>& globbing_patterns)
{
	std::vector<pcre2_code*> ret;
	pcre2_code* regex;

	for (std::wstring pattern : globbing_patterns) {
		regex = glob_to_regex(pattern);
		if (regex)
			ret.push_back(regex);
	}

	return ret;
}

static void free_globbing_vector(std::vector<pcre2_code*>& patterns) {
	for (pcre2_code* regex : patterns)
		pcre2_code_free(regex);
}

static std::string to_utf8(const std::wstring& wstr) {
	if (wstr.empty())
		return std::string();
	int len = WideCharToMultiByte(CP_UTF8, 0, wstr.c_str(), -1, NULL, 0, NULL, NULL);
	if (len == 0)
		return std::string();
	std::string utf8_str(len, 0);
	WideCharToMultiByte(CP_UTF8, 0, wstr.c_str(), -1, &utf8_str[0], len, NULL, NULL);
	return utf8_str;
}

static bool matches_globbing_vector(wchar_t* filename, std::vector<pcre2_code*>& patterns) {
	std::string afilename;
	pcre2_match_data* md;
	int rc;

	afilename = to_utf8(filename);

	for (pcre2_code* regex : patterns) {
		md = pcre2_match_data_create_from_pattern(regex, NULL);
		rc = pcre2_match(regex, (PCRE2_SPTR)afilename.c_str(), PCRE2_ZERO_TERMINATED, 0, 0, md, NULL);
		pcre2_match_data_free(md);
		if (rc > 0)
			return true;
	}

	return false;
}

static void ParseIniFilesRecursive(Globals& G, wchar_t* migoto_path, const std::wstring& rel_path, std::vector<pcre2_code*>& exclude)
{
	std::set<std::wstring, WStringInsensitiveLess> ini_files, directories;
	WIN32_FIND_DATA find_data;
	HANDLE hFind;
	std::wstring search_path, ini_path, ini_namespace;

	search_path = std::wstring(migoto_path) + rel_path + L"\\*";
	//printf("    Searching \"%S\"\n", search_path.c_str());

	hFind = FindFirstFile(search_path.c_str(), &find_data);
	if (hFind == INVALID_HANDLE_VALUE) {
		//printf("    Recursive include path \"%S\" not found\n", search_path.c_str());
		return;
	}

	do {
		if (matches_globbing_vector(find_data.cFileName, exclude)) {
			//printf("    Excluding \"%S\"\n", find_data.cFileName);
			continue;
		}

		if (find_data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
			if (wcscmp(find_data.cFileName, L".") && wcscmp(find_data.cFileName, L".."))
				directories.insert(std::wstring(find_data.cFileName));
		}
		else if (!wcscmp(find_data.cFileName + wcslen(find_data.cFileName) - 4, L".ini")) {
			ini_files.insert(std::wstring(find_data.cFileName));
		}
	} while (FindNextFile(hFind, &find_data));

	FindClose(hFind);

	for (std::wstring i : ini_files) {
		ini_namespace = rel_path + std::wstring(L"\\") + i;
		ini_path = std::wstring(migoto_path) + ini_namespace;
		//printf("    Processing \"%S\"\n", ini_path.c_str());
		ParseNamespacedIniFile(G, ini_path.c_str(), &ini_namespace);
	}

	for (std::wstring i : directories) {
		ini_namespace = rel_path + std::wstring(L"\\") + i;
		ParseIniFilesRecursive(G, migoto_path, ini_namespace, exclude);
	}
}

static bool IniHasKey(Globals& G, const wchar_t* section, const wchar_t* key)
{
	try {
		return !!G.ini_sections.at(section).kv_map.count(key);
	}
	catch (std::out_of_range) {
		return false;
	}
}

static void _GetIniSection(IniSections* custom_ini_sections, IniSectionVector** key_vals, const wchar_t* section)
{
	static IniSectionVector empty_section_vector;

	try {
		*key_vals = &custom_ini_sections->at(section).kv_vec;
	}
	catch (std::out_of_range) {
		//printf("GetIniSection() called on a section not in the ini_sections map: %S\n", section);
		*key_vals = &empty_section_vector;
	}
}

void GetIniSection(Globals& G, IniSectionVector** key_vals, const wchar_t* section)
{
	return _GetIniSection(&G.ini_sections, key_vals, section);
}

const std::wstring& GetIniSectionNamespace(Globals& G, const wchar_t* section)
{
	auto it = G.ini_sections.find(section);

	if (it != G.ini_sections.end() && !it->second.ini_namespace.empty())
		return it->second.ini_namespace;

	//return G->gDefaultNamespace;
	return L"d3dx.ini";
}

const std::wstring& GetIniNamespace(Globals& G, const wchar_t* section, const std::wstring* override)
{
	return override ? *override : GetIniSectionNamespace(G, section);
}

int GetIniString(Globals& G, const wchar_t* section, const wchar_t* key, const wchar_t* def,
	wchar_t* ret, unsigned size)
{
	int rc;
	bool found = false;

	auto ini_section = G.ini_sections.find(section);

	if (ini_section != G.ini_sections.end()) {
		auto& kv_map = ini_section->second.kv_map;
		auto kv_pair = kv_map.find(key);
		if (kv_pair != kv_map.end()) {
			const std::wstring& val = kv_pair->second;
			if (wcsncpy_s(ret, size, val.c_str(), _TRUNCATE)) {
				//IniWarningW(L"\"%ls=%ls\" too long\n - [%ls]\n", key, val.c_str(), section);
				rc = size - 1;
			}
			else {
				rc = (int)wcslen(ret);
			}
			found = true;
		}
	}
	if (!found) {
		if (def) {
			if (wcscpy_s(ret, size, def)) {
				//DoubleBeepExit();
			}
			else
				rc = (int)wcslen(ret);
		}
		else {
			ret[0] = L'\0';
			rc = 0;
		}
	}

	return rc;
}

bool GetIniString(Globals& G, const wchar_t* section, const wchar_t* key, const wchar_t* def, std::string* ret)
{
	std::wstring wret;
	bool found = false;

	if (!ret) {
		//printf("BUG: Misuse of GetIniString()\n");
		//DoubleBeepExit();
	}

	auto ini_section = G.ini_sections.find(section);
	if (ini_section != G.ini_sections.end()) {
		auto& kv_map = ini_section->second.kv_map;
		auto kv_pair = kv_map.find(key);
		if (kv_pair != kv_map.end()) {
			wret = kv_pair->second;
			found = true;
		}
	}
	if (!found) {
		if (def)
			wret = def;
		else
			wret = L"";
	}

	*ret = std::string(wret.begin(), wret.end());
	return found;
}

static std::vector<std::wstring> GetIniStringMultipleKeys(Globals& G, const wchar_t* section, const wchar_t* key)
{
	std::vector<std::wstring> ret;
	IniSectionVector* sv = NULL;
	IniSectionVector::iterator entry;

	GetIniSection(G, &sv, section);
	for (entry = sv->begin(); entry < sv->end(); entry++) {
		if (!_wcsicmp(key, entry->first.c_str()))
			ret.push_back(entry->second);
	}

	return ret;
}

int GetIniStringAndLog(Globals& G, const wchar_t* section, const wchar_t* key,
	const wchar_t* def, wchar_t* ret, unsigned size)
{
	int rc = GetIniString(G, section, key, def, ret, size);

	//if (rc)
		//LogInfo("  %S=%S\n", key, ret);

	return rc;
}
static bool GetIniStringAndLog(Globals& G, const wchar_t* section, const wchar_t* key,
	const wchar_t* def, std::string* ret)
{
	bool rc = GetIniString(G, section, key, def, ret);

	//if (rc)
		//LogInfo("  %S=%s\n", key, ret->c_str());

	return rc;
}

const std::wstring* GetIniWstring(Globals& G, const wchar_t* section, const wchar_t* key)
{
	auto section_it = G.ini_sections.find(section);
	if (section_it == G.ini_sections.end())
		return nullptr;

	auto value_it = section_it->second.kv_map.find(key);
	if (value_it == section_it->second.kv_map.end())
		return nullptr;

	return &value_it->second;
}

inline std::wstring NormalizeString(const std::wstring& value)
{
	std::wstring normalized = value;
	std::transform(normalized.begin(), normalized.end(), normalized.begin(), towlower);
	return normalized;
}

bool ParseBinaryLiterals(const std::wstring& input, size_t start, uint64_t& out, size_t& length)
{
	uint64_t value = 0;
	length = 0;

	for (; start < input.size(); ++start, ++length)
	{
		const wchar_t c = input[start];

		if (c != L'0' && c != L'1')
			break;

		// uint64_t can hold at most 64 binary digits.
		if (length >= 64)
			return false;

		value <<= 1;

		if (c == L'1')
			value |= 1;
	}

	if (length == 0)
		return false;

	out = value;
	return true;
}

template<typename T, typename Converter>
bool ParseIniExpression(
	Globals& G,
	const std::wstring* ini_namespace_override,
	const wchar_t* section,
	const wchar_t* key,
	const std::wstring& value,
	T& out,
	bool warn,
	Converter&& convert,
	bool normalize = true)
{
	const std::wstring& ini_namespace = GetIniNamespace(G, section, ini_namespace_override);

	// Expression parsing is case-insensitive.
	const std::wstring& expression_text = normalize ? NormalizeString(value) : value;

	CommandListExpression expression;

	if (!expression.parse(G, &expression_text, &ini_namespace, nullptr))
	{
		if (warn)
		{
			/*IniWarningW(
				L"Unable to parse %ls expression for \"%ls\": \"%ls\"\n"
				L" - [%ls] @ [%ls]\n",
				IniValueTypeName<T>::value, key, value.c_str(),
				section, ini_namespace.c_str());*/
		}
		return false;
	}

	float expression_value;

	if (!expression.static_evaluate(&expression_value, true))
	{
		if (warn)
		{
			/*IniWarningW(
				L"%ls expression for \"%ls\" cannot be statically evaluated: \"%ls\"\n"
				L" - [%ls] @ [%ls]\n",
				IniValueTypeName<T>::value, key, value.c_str(),
				section, ini_namespace.c_str());*/
		}
		return false;
	}

	if (!convert(expression_value, out))
	{
		if (warn)
		{
			/*IniWarningW(
				L"Expression result \"%f\" for \"%ls\" %ls conversion is invalid: \"%ls\"\n"
				L" - [%ls] @ [%ls]\n",
				expression_value, key, IniValueTypeName<T>::value, value.c_str(),
				section, ini_namespace.c_str());*/
		}
		return false;
	}

	return true;
}

inline void SetFound(bool* found, bool value) noexcept
{
	if (found)
		*found = value;
}

template<typename T, typename Parser, typename Logger>
T GetIniValue(
	Globals& G,
	const wchar_t* section,
	const wchar_t* key,
	T def,
	bool* found,
	bool warn,
	Parser&& parser,
	Logger&& logger)
{
	SetFound(found, false);

	const std::wstring* val = GetIniWstring(G, section, key);
	if (!val)
		return def;

	if (val->empty())
	{
		if (warn)
		{
			/*IniWarningW(
				L"Unable to parse %ls value for \"%ls\" from empty string\n"
				L" - [%ls] @ [%ls]\n",
				IniValueTypeName<T>::value, key,
				section, GetIniSectionNamespace(section).c_str());*/
		}
		return def;
	}

	T result{};
	if (!parser(G, section, key, *val, result, warn, nullptr))
		return def;

	SetFound(found, true);

	logger(key, result);

	return result;
}

inline bool ConvertExpressionToFloat(float expr, float& out) noexcept
{
	// Preserve the evaluated IEEE-754 value, including NaN and �infinity.
	out = expr;
	return true;
}

// std::from_chars only accepts narrow characters.
// Numeric literals are pure ASCII once the leading whitespace is skipped,
// so a value containing anything else is left to the expression parser.
// The whitespace set is iswspace, as wcstoll and wcstof used,
// and a single '+' is dropped since from_chars rejects it.
static bool NarrowNumericLiteral(const std::wstring& val, std::string& out)
{
	out.clear();
	out.reserve(val.size());

	size_t i = 0;
	while (i < val.size() && std::iswspace(val[i]))
		i++;

	for (; i < val.size(); i++)
	{
		if (val[i] > 0x7F)
			return false;
		out.push_back(static_cast<char>(val[i]));
	}

	// Leave the '+' of "+-5" or "++5" in place so from_chars rejects them.
	if (out.size() > 1 && out[0] == '+' && out[1] != '+' && out[1] != '-')
		out.erase(0, 1);

	return true;
}

// Returns true for a whole-string literal and sets ec from from_chars.
// An empty value counts as zero. On result_out_of_range, out is left untouched:
// ParseIntValue saturates it, and TryParseFloatLiteral falls back to wcstof.
// Returns false for anything else.
template <typename T, typename... Args>
static bool TryParseNumericLiteral(const std::wstring& val, std::string& narrow, T& out, std::errc& ec, Args... args)
{
	// wcstoll and wcstof read an empty value as a literal zero.
	if (val.empty())
	{
		out = T{};
		ec = std::errc{};
		narrow.clear();
		return true;
	}

	if (!NarrowNumericLiteral(val, narrow))
		return false;

	const char* first = narrow.data();
	const char* last = first + narrow.size();
	auto result = std::from_chars(first, last, out, args...);
	ec = result.ec;

	return result.ptr == last && ec != std::errc::invalid_argument;
}

// wcstof, with out-of-range results set here rather than left to the CRT:
// overflow is ±infinity, and underflow keeps the ±0 or denormal wcstof gives.
// MSVC documents HUGE_VALF as the largest representable float,
// so ±infinity on overflow is not taken for granted.
float WcstofWithInfinity(const wchar_t* str, wchar_t** end)
{
	errno = 0;
	float out = std::wcstof(str, end);

	// An underflow result is below 1 in magnitude, an overflow result is not:
	if (errno == ERANGE && std::fabs(out) >= 1.0f)
		out = std::copysign(std::numeric_limits<float>::infinity(), out);

	return out;
}

// Hex floats (0x1p3) have no from_chars equivalent without stripping the prefix,
// so anything it rejects gets the wcstof it replaced; this keeps the accepted set.
// It also serves out_of_range literals: from_chars gives no value for them,
// and no way to tell overflow from underflow.
static bool TryParseFloatWithWcstof(const std::wstring& val, float& out)
{
	wchar_t* end = nullptr;
	out = WcstofWithInfinity(val.c_str(), &end);

	return *end == L'\0';
}

// Whole-string literal only: for callers that must not use the expression parser.
bool TryParseFloatLiteral(const std::wstring& val, float& out)
{
	std::string narrow;
	std::errc ec;

	if (TryParseNumericLiteral(val, narrow, out, ec) && ec != std::errc::result_out_of_range)
		return true;

	return TryParseFloatWithWcstof(val, out);
}

bool ParseFloatValue(Globals& G, const wchar_t* section, const wchar_t* key, const std::wstring& val, float& out, bool warn = true, const std::wstring* ini_namespace_override = nullptr)
{
	if (TryParseFloatLiteral(val, out))
		return true;

	return ParseIniExpression(G, ini_namespace_override, section, key, val, out, warn, ConvertExpressionToFloat);
}

inline void LogIniFloat(const wchar_t* key, float value)
{
	//LogInfoW(L"  %ls=%f\n", key, value);
}

float GetIniFloat(Globals& G, const wchar_t* section, const wchar_t* key, float def, bool* found)
{
	return GetIniValue(G, section, key, def, found, true, ParseFloatValue, LogIniFloat);
}

inline bool ConvertExpressionToInt(float expr, int& out) noexcept
{
	// Saturate infinities and out-of-range values. Map NaN to zero.
	if (std::isnan(expr))
		out = 0;
	else if (expr <= static_cast<float>(INT_MIN))
		out = INT_MIN;
	else if (expr >= static_cast<float>(INT_MAX))
		out = INT_MAX;
	else
		out = static_cast<int>(expr);

	return true;
}

bool ParseIntValue(Globals& G, const wchar_t* section, const wchar_t* key, const std::wstring& val, int& out, bool warn = false, const std::wstring* ini_namespace_override = nullptr)
{
	std::string narrow;
	std::errc ec;
	long long n = 0;

	if (TryParseNumericLiteral(val, narrow, n, ec, 10))
	{
		if (ec == std::errc::result_out_of_range)
		{
			// Saturate integer literal overflow.
			out = (narrow[0] == '-') ? INT_MIN : INT_MAX;
		}
		else
		{
			if (n < INT_MIN)
				out = INT_MIN;
			else if (n > INT_MAX)
				out = INT_MAX;
			else
				out = static_cast<int>(n);
		}
		return true;
	}

	return ParseIniExpression(G, ini_namespace_override, section, key, val, out, warn, ConvertExpressionToInt);
}

inline void LogIniInt(const wchar_t* key, int value)
{
	//LogInfoW(L"  %ls=%d\n", key, value);
}

int GetIniInt(Globals& G, const wchar_t* section, const wchar_t* key, int def, bool* found, bool warn)
{
	return GetIniValue<int>(G, section, key, def, found, warn, ParseIntValue, LogIniInt);
}

inline bool ConvertExpressionToBool(float expr, bool& out) noexcept
{
	// NaN is false; all other non-zero values (including �infinity) are true.
	out = !std::isnan(expr) && expr != 0.0f;
	return true;
}

bool ParseBoolValue(Globals& G, const wchar_t* section, const wchar_t* key, const std::wstring& val, bool& out, bool warn = false, const std::wstring* ini_namespace_override = nullptr)
{
	std::wstring normalized = NormalizeString(val);

	if (normalized == L"1" || normalized == L"true" || normalized == L"yes" || normalized == L"on")
	{
		out = true;
		return true;
	}

	if (normalized == L"0" || normalized == L"false" || normalized == L"no" || normalized == L"off")
	{
		out = false;
		return true;
	}

	return ParseIniExpression(G, ini_namespace_override, section, key, normalized, out, warn, ConvertExpressionToBool, false);
}

inline void LogIniBool(const wchar_t* key, bool value)
{
	//LogInfoW(L"  %ls=%d\n", key, value ? 1 : 0);
}

bool GetIniBool(Globals& G, const wchar_t* section, const wchar_t* key, bool def, bool* found, bool warn)
{
	return GetIniValue<bool>(G, section, key, def, found, warn, ParseBoolValue, LogIniBool);
}

static UINT64 GetIniHash(Globals& G, const wchar_t* section, const wchar_t* key, UINT64 def, bool* found)
{
	std::string val;
	UINT64 ret = def;
	int len;

	if (found)
		*found = false;

	if (GetIniString(G, section, key, NULL, &val)) {
		if (sscanf_s(val.c_str(), "%16llx%n", &ret, &len) != 1 || len != val.length()) {
			std::wstring ini_namespace = G.ini_sections[section].ini_namespace;
			//wprintf(L"[WARNING] Hash parse error: %ls=%S - [%ls] @ [%ls]\n", key, val.c_str(), section, ini_namespace.c_str());
			ret = def;
		}
		else {
			if (found)
				*found = true;
			//printf("  %S=%016llx\n", key, ret);
		}
	}

	return ret;
}

template <class T1, class T>
T GetIniEnumClass(Globals& G, const wchar_t* section, const wchar_t* key, T def, bool* found,
	struct EnumName_t<const wchar_t*, T>* enum_names)
{
	wchar_t val[MAX_PATH];
	T ret = def;
	bool tmp_found;

	if (found)
		*found = false;

	if (GetIniString(G, section, key, 0, val, MAX_PATH)) {
		ret = lookup_enum_val<const wchar_t*, T>(enum_names, val, def, &tmp_found);
		if (tmp_found) {
			if (found)
				*found = tmp_found;
			//LogInfo("  %S=%S\n", key, val);
		}
		else {
			//IniWarningW(L"Unknown Enum: %ls=%ls\n - [%ls]\n", key, val, section);
		}
	}

	return ret;
}

template <class T>
T GetIniEnumClass(Globals& G, const wchar_t* section, const wchar_t* key, T def, bool* found,
	struct EnumName_t<const wchar_t*, T>* enum_names)
{
	return GetIniEnumClass<const wchar_t*, T>(G, section, key, def, found, enum_names);
}

// char* specialisation of the above. No character limit
template <class T1, class T>
T GetIniEnumClass(Globals& G, const wchar_t* section, const wchar_t* key, T def, bool* found,
	struct EnumName_t<const char*, T>* enum_names)
{
	std::string val;
	T ret = def;
	bool tmp_found;

	if (found)
		*found = false;

	if (GetIniString(G, section, key, 0, &val)) {
		ret = lookup_enum_val<const char*, T>(enum_names, val.c_str(), def, &tmp_found);
		if (tmp_found) {
			if (found)
				*found = tmp_found;
			//LogInfo("  %S=%s\n", key, val.c_str());
		}
		else {
			//IniWarningW(L"Unknown Enum: %ls=%S\n - [%ls]\n", key, val.c_str(), section);
		}
	}

	return ret;
}

enum class TransitionType {
	INVALID = -1,
	LINEAR,
	COSINE,
};
static EnumName_t<const char*, TransitionType> TransitionTypeNames[] = {
	{"linear", TransitionType::LINEAR},
	{"cosine", TransitionType::COSINE},
	{NULL, TransitionType::INVALID} // End of list marker
};

enum class MarkingMode {
	SKIP,
	ORIGINAL,
	PINK,
	MONO,

	INVALID, // Must be last - used for next_marking_mode
};
static EnumName_t<const wchar_t*, MarkingMode> MarkingModeNames[] = {
	{L"skip", MarkingMode::SKIP},
	{L"mono", MarkingMode::MONO},
	{L"original", MarkingMode::ORIGINAL},
	{L"pink", MarkingMode::PINK},
	{NULL, MarkingMode::INVALID} // End of list marker
};

// Explicit template expansion is necessary to generate these functions for
// the compiler to generate them so they can be used from other source files:
template TransitionType GetIniEnumClass<const char*, TransitionType>(Globals& G, const wchar_t* section, const wchar_t* key, TransitionType def, bool* found,
	struct EnumName_t<const char*, TransitionType>* enum_names);
template MarkingMode GetIniEnumClass<const wchar_t*, MarkingMode>(Globals& G, const wchar_t* section, const wchar_t* key, MarkingMode def, bool* found,
	struct EnumName_t<const wchar_t*, MarkingMode>* enum_names);

static void GetUserConfigPath(Globals& G, const wchar_t* migoto_path)
{
	std::string tmp;
	std::wstring rel_path;

	GetIniString(G, L"Include", L"user_config", L"d3dx_user.ini", &tmp);
	rel_path = std::wstring(tmp.begin(), tmp.end());
	if (tmp[1] != ':' && tmp[0] != '\\')
		G.user_config = std::wstring(migoto_path) + rel_path;
	else
		G.user_config = rel_path;
}

static void ParseIncludedIniFiles(Globals& G, const std::wstring& base_path)
{
	IniSections include_sections;
	IniSections::iterator lower, upper, i;
	const std::wstring* section_id;
	IniSectionVector* section = NULL;
	IniSectionVector::iterator entry;
	std::wstring* key, * val;
	std::unordered_set<std::wstring> seen;
	std::wstring namespace_path, rel_path, ini_path;
	std::vector<pcre2_code*> exclude;

	wchar_t migoto_path[MAX_PATH] = {};
	wcsncpy_s(migoto_path, MAX_PATH, base_path.c_str(), _TRUNCATE);


	GetUserConfigPath(G, migoto_path);

	exclude = globbing_vector_to_regex(GetIniStringMultipleKeys(G, L"Include", L"exclude_recursive"));

	do {
		lower = G.ini_sections.lower_bound(std::wstring(L"Include"));
		upper = prefix_upper_bound(G.ini_sections, std::wstring(L"Include"));
		include_sections.clear();
		include_sections.insert(lower, upper);
		G.ini_sections.erase(lower, upper);

		for (i = include_sections.begin(); i != include_sections.end(); i++) {
			section_id = &i->first;
			//LogInfo("[%S]\n", section_id->c_str());

			_get_namespaced_section_path(&include_sections, section_id->c_str(), &namespace_path);

			_GetIniSection(&include_sections, &section, section_id->c_str());

			for (entry = section->begin(); entry < section->end(); entry++) {
				key = &entry->first;
				val = &entry->second;

				//printf("  %S=%S\n", key->c_str(), val->c_str());

				rel_path = namespace_path + *val;

				if (seen.count(rel_path)) {
					//wprintf(L"[WARNING] File included multiple times: %ls - [%ls]\n", rel_path.c_str(), section_id->c_str());
					continue;
				}

				seen.insert(rel_path);

				switch (key->size())
				{
				case 7: // include
					if (!wcscmp(key->c_str(), L"include")) {
						ini_path = std::wstring(migoto_path) + rel_path;
						ParseNamespacedIniFile(G, ini_path.c_str(), &rel_path);
						continue;
					}
					break;

				case 11: // user_config
					if (!wcscmp(key->c_str(), L"user_config")) {
						// Handled below
						continue;
					}
					break;

				case 17: // include_recursive / exclude_recursive
					if (key->c_str()[0] == L'i') {
						if (!wcscmp(key->c_str(), L"include_recursive")) {
							ParseIniFilesRecursive(G, migoto_path, rel_path, exclude);
							continue;
						}
					}
					else if (key->c_str()[0] == L'e') {
						if (!wcscmp(key->c_str(), L"exclude_recursive")) {
							// Handled above
							continue;
						}
					}
					break;
				}

				/*wprintf(L"Unrecognised entry: %ls=%ls\n - [%ls] @ [%ls]\n",
					key->c_str(), val->c_str(), section_id->c_str(), namespace_path.c_str());*/
			}
		}
	} while (!include_sections.empty());

	free_globbing_vector(exclude);
}

static void ParsePersistentSettings(Globals& G)
{
	DWORD attrib = GetFileAttributes(G.user_config.c_str());
	if (attrib == INVALID_FILE_ATTRIBUTES)
		return;
	ParseNamespacedIniFile(G, G.user_config.c_str(), &G.user_config);
}

static CustomResource* ParseResourceSection(Globals& G, const wchar_t* section_name, const wchar_t* resource_id_suffix)
{
	//wchar_t setting[MAX_PATH];

	std::wstring resource_id(section_name);
	if (resource_id_suffix != nullptr) {
		resource_id += L"_";
		resource_id += resource_id_suffix;
	}

	std::transform(resource_id.begin(), resource_id.end(), resource_id.begin(), ::towlower);

	CustomResource* custom_resource = &G.customResources[resource_id];
	custom_resource->name = resource_id;
	//custom_resource->pool_index = -2;

	//custom_resource->max_copies_per_frame = GetIniInt(G, section_name, L"max_copies_per_frame", 0, NULL);

	//if (GetIniStringAndLog(G, section_name, L"filename", 0, setting, MAX_PATH)) {
	//	// If this section was not in the main d3dx.ini, look
	//	// for a file relative to the config it came from
	//	// first, then try relative to the 3DMigoto directory:
	//	wstring namespace_path;
	//	get_namespaced_section_path(section_name, &namespace_path);
	//	bool found = false;
	//	wchar_t path[MAX_PATH];
	//	if (!namespace_path.empty()) {
	//		GetModuleFileName(migoto_handle, path, MAX_PATH);
	//		wcsrchr(path, L'\\')[1] = 0;
	//		wcscat(path, namespace_path.c_str());
	//		wcscat(path, setting);
	//		if (GetFileAttributes(path) != INVALID_FILE_ATTRIBUTES)
	//			found = true;
	//	}
	//	if (!found) {
	//		GetModuleFileName(migoto_handle, path, MAX_PATH);
	//		wcsrchr(path, L'\\')[1] = 0;
	//		wcscat(path, setting);
	//	}
	//	custom_resource->filename = path;
	//}

	//custom_resource->override_type = GetIniEnumClass(section_name, L"type", CustomResourceType::INVALID, NULL, CustomResourceTypeNames);

	//if (GetIniString(G, section_name, L"format", 0, setting, MAX_PATH)) {
	//	custom_resource->override_format = ParseFormatString(setting, true);
	//	if (custom_resource->override_format == (DXGI_FORMAT)-1) {
	//		IniWarningW(L"Unknown format \"%ls\"\n - [%ls]\n", setting, section_name);
	//	}
	//	else {
	//		LogInfo("  format=%s\n", TexFormatStr(custom_resource->override_format));
	//	}
	//}

	//custom_resource->override_color_space = GetIniEnumClass(section_name, L"color_space", CustomColorSpace::DEFAULT, NULL, CustomColorSpaceNames);
	//custom_resource->override_width = GetIniInt(section_name, L"width", -1, NULL);
	//custom_resource->override_height = GetIniInt(section_name, L"height", -1, NULL);
	//custom_resource->override_depth = GetIniInt(section_name, L"depth", -1, NULL);
	//custom_resource->override_mips = GetIniInt(section_name, L"mips", -1, NULL);
	//custom_resource->override_array = GetIniInt(section_name, L"array", -1, NULL);
	//custom_resource->override_msaa = GetIniInt(section_name, L"msaa", -1, NULL);
	//custom_resource->override_msaa_quality = GetIniInt(section_name, L"msaa_quality", -1, NULL);
	//custom_resource->override_byte_width = GetIniInt(section_name, L"byte_width", -1, NULL);
	//custom_resource->override_stride = GetIniInt(section_name, L"stride", -1, NULL);

	//custom_resource->width_multiply = GetIniFloat(section_name, L"width_multiply", 1.0f, NULL);
	//custom_resource->height_multiply = GetIniFloat(section_name, L"height_multiply", 1.0f, NULL);

	//if (GetIniStringAndLog(section_name, L"bind_flags", 0, setting, MAX_PATH)) {
	//	custom_resource->override_bind_flags = parse_enum_option_string<const wchar_t*, CustomResourceBindFlags, wchar_t*>
	//		(CustomResourceBindFlagNames, setting, NULL);
	//}

	//if (GetIniStringAndLog(section_name, L"misc_flags", 0, setting, MAX_PATH)) {
	//	custom_resource->override_misc_flags = parse_enum_option_string<const wchar_t*, ResourceMiscFlags, wchar_t*>
	//		(ResourceMiscFlagNames, setting, NULL);
	//}

	//ParseResourceInitialData(custom_resource, section_name);

	return custom_resource;
}

static CustomResourcePool* ParseResourcePoolSection(Globals& G, const wchar_t* section_name)
{
	int pool_size = GetIniInt(G, section_name, L"pool_size", 1, NULL);

	if (pool_size < 1)
		return nullptr;

	std::wstring pool_id = section_name;
	std::transform(pool_id.begin(), pool_id.end(), pool_id.begin(), ::towlower);

	CustomResourcePool* pool = &G.customResourcePools[pool_id];

	pool->name = pool_id;
	
	pool->index_type = GetIniEnumClass(G, section_name, L"pool_index_type", PoolIndexType::RING, NULL, PoolIndexTypeNames);
	/*pool->lazy_initialization = GetIniBool(section_name, L"pool_lazy_initialization", true, NULL);
	pool->element_type_switch_reset = GetIniBool(section_name, L"pool_element_type_switch_reset", true, NULL);
	pool->allocate_slot_on_missing = GetIniBool(section_name, L"pool_allocate_slot_on_missing", false, NULL);

	int expiration_timeout_frames = GetIniInt(section_name, L"pool_expiration_timeout_frames", -1, NULL);
	if (expiration_timeout_frames >= 0)
		pool->expiration_timeout_frames = (unsigned)expiration_timeout_frames;
	pool->reset_expired_elements = GetIniBool(section_name, L"pool_expiration_reset_elements", true, NULL);
	pool->read_refreshes_expiration = GetIniBool(section_name, L"pool_expiration_refresh_on_read", false, NULL);

	int spatial_radius = GetIniInt(section_name, L"pool_spatial_radius", 1, NULL);
	if (spatial_radius < 1) {
		IniWarningW(L"Specified spatial radius \"%d\" is below minimum \"1\".\n - [%ls]\n", spatial_radius, pool->name.c_str());
		spatial_radius = 1;
	}
	pool->spatial_radius = spatial_radius;

	pool->resource_template = ParseResourceSection(section_name, L"template");

	pool->resource_template->pool = pool;
	pool->resource_template->pool_index = -1;

	bool persist_variables = GetIniBool(section_name, L"pool_persist_variables", false, NULL);
	if (persist_variables && pool->index_type != PoolIndexType::RING) {
		persist_variables = false;
		IniWarningW(L"Pool variables persistence is not supported for \"%ls\" index type (\"ring\" index only feature).\n - [%ls]\n",
			lookup_enum_name(PoolIndexTypeNames, pool->index_type), pool->name.c_str());
	}

	pool->variable_template = std::make_unique<CommandListVariable>(
		pool_id + L"_template",
		GetIniFloat(section_name, L"pool_variable_default_value", 0, NULL),
		persist_variables ? VariableFlags::PERSIST : VariableFlags::NONE
	);

	pool->Initialize(pool_size);*/

	return pool;
}

static void ParseResourceSections(Globals& G)
{
	//ClearDeferredBindFlags();
	G.customResourcePools.clear();
	G.customResources.clear();

	IniSections::iterator lower = G.ini_sections.lower_bound(std::wstring(L"Pool"));
	IniSections::iterator upper = prefix_upper_bound(G.ini_sections, std::wstring(L"Pool"));

	for (IniSections::iterator i = lower; i != upper; i++) {
		std::wstring section_name = i->first;

		//LogInfoW(L"[%s]\n", section_name.c_str());

		ParseResourcePoolSection(G, section_name.c_str());
	}

	lower = G.ini_sections.lower_bound(std::wstring(L"Resource"));
	upper = prefix_upper_bound(G.ini_sections, std::wstring(L"Resource"));

	for (IniSections::iterator i = lower; i != upper; i++) {
		std::wstring section_name = i->first;

		//LogInfoW(L"[%s]\n", section_name.c_str());

		ParseResourceSection(G, section_name.c_str(), nullptr);
	}
}

static ResourceFilter* ParseFilterSection(Globals& G, const wchar_t* section_name)
{
	wchar_t setting[MAX_PATH];

	std::wstring filter_id(section_name);

	// Convert section name to lower case so our keys will be consistent in the unordered_map:
	std::transform(filter_id.begin(), filter_id.end(), filter_id.begin(), ::towlower);

	ResourceFilter* filter = &G.resourceFilters[filter_id];
	filter->name = filter_id;

	if (GetIniString(G, section_name, L"match_format", 0, setting, MAX_PATH)) {
		filter->match_format = ParseFormatString(setting, true);
		if (filter->match_format == (DXGI_FORMAT)-1) {
			//IniWarningW(L"Unknown match_format \"%ls\"\n - [%ls]\n", setting, section_name);
		}
		else {
			//LogInfo("  match_format=%s\n", TexFormatStr(filter->match_format));
			filter->is_empty = false;
		}
	}

	bool found = false;
	filter->match_dhash = GetIniHash(G, section_name, L"match_dhash", 0, &found);
	if (found)
		filter->is_empty = false;

	filter->match_confidence = GetIniFloat(G, section_name, L"match_confidence", 0.75f, &found);
	filter->match_confidence = std::min(std::max(0.0f, filter->match_confidence), 1.0f);
	if (found)
		filter->is_empty = false;

	return filter;
}

static void ParseFilterSections(Globals& G)
{
	G.resourceFilters.clear();

	IniSections::iterator lower = G.ini_sections.lower_bound(std::wstring(L"Filter"));
	IniSections::iterator upper = prefix_upper_bound(G.ini_sections, std::wstring(L"Filter"));

	for (IniSections::iterator i = lower; i != upper; i++) {
		std::wstring section_name = i->first;

		//LogInfoW(L"[%s]\n", section_name.c_str());

		ParseFilterSection(G, section_name.c_str());
	}
}

static bool ParseCommandListLine(Globals& G, const wchar_t* ini_section,
	const wchar_t* lhs, std::wstring* rhs, std::wstring* raw_line,
	CommandList* command_list,
	CommandList* explicit_command_list,
	CommandList* pre_command_list,
	CommandList* post_command_list,
	const std::wstring* ini_namespace, const std::wstring& full_path, int line_index)
{
	// We only care about FlowControl & VariableAssignment
	// and GeneralCommand to check "run" commandlist

	if (ParseCommandListVariableAssignment(G, ini_section, lhs, rhs, raw_line, command_list, pre_command_list, post_command_list, ini_namespace))
		return true;

	if (raw_line && !explicit_command_list &&
		ParseCommandListFlowControl(G, ini_section, raw_line, pre_command_list, post_command_list, ini_namespace, full_path, line_index))
		return true;

	if (ParseCommandListGeneralCommands(G, lhs, rhs, ini_namespace, full_path, line_index, raw_line))
		return true;

	/*if (ParseCommandListIniParamOverride(ini_section, lhs, rhs, command_list, ini_namespace))
		return true;*/

	/*if (ParseCommandListResourceCopyTargetDirective(ini_section, lhs, rhs, command_list, ini_namespace))
		return true;*/

	/*if (ParseCommandListResourceFilterTargetDirective(ini_section, lhs, rhs, command_list, ini_namespace))
		return true;*/

	return false;
}

static void ParseCommandList(Globals& G, const wchar_t* id,
	CommandList* pre_command_list, CommandList* post_command_list,
	const wchar_t* whitelist[], bool register_command_lists = true)
{
	IniSectionVector* section = NULL;
	IniSectionVector::iterator entry;
	std::wstring* key, * val, * raw_line;
	const wchar_t* key_ptr;
	CommandList* command_list, * explicit_command_list;
	IniSectionSet whitelisted_keys;
	CommandListScope scope;
	int i;

	if (!IsCommandListSection(id)) {
		//wprintf(L"BUG: ParseCommandList() called on a section not in the CommandListSections list: %s\n", id);
		//DoubleBeepExit();
	}

	scope.emplace_front();

	//printf("Registering command list: %S\n", id);
	pre_command_list->ini_section = id;
	pre_command_list->post = false;
	pre_command_list->scope = &scope;
	if (register_command_lists)
		G.registered_command_lists.push_back(pre_command_list);
	if (post_command_list) {
		post_command_list->ini_section = id;
		post_command_list->post = true;
		post_command_list->scope = &scope;
		if (register_command_lists)
			G.registered_command_lists.push_back(post_command_list);
	}

	GetIniSection(G, &section, id);
	for (entry = section->begin(); entry < section->end(); entry++) {
		key = &entry->first;
		val = &entry->second;
		raw_line = &entry->raw_line;

		std::transform(key->begin(), key->end(), key->begin(), ::towlower);
		std::transform(val->begin(), val->end(), val->begin(), ::towlower);
		std::transform(raw_line->begin(), raw_line->end(), raw_line->begin(), ::towlower);

		if (whitelist) {
			for (i = 0; whitelist[i]; i++) {
				if (!key->compare(whitelist[i]))
					break;
			}
			if (whitelist[i]) {
				if (whitelisted_keys.count(key->c_str())) {
					//wprintf(L"[WARNING] Duplicate non-command list key found: %ls - [%ls]\n", key->c_str(), id);
				}
				whitelisted_keys.insert(key->c_str());

				continue;
			}
		}

		command_list = pre_command_list;
		explicit_command_list = NULL;
		key_ptr = key->c_str();
		if (post_command_list) {
			if (!key->compare(0, 5, L"post ")) {
				key_ptr += 5;
				command_list = post_command_list;
				explicit_command_list = post_command_list;
			}
			else if (!key->compare(0, 4, L"pre ")) {
				key_ptr += 4;
				explicit_command_list = pre_command_list;
			}
		}

		if (ParseCommandListLine(G, id, key_ptr, val, raw_line, command_list, explicit_command_list, pre_command_list, post_command_list,
			&entry->ini_namespace, entry->full_path, entry->line_index)) {
			//wprintf(L"  %ls\n", raw_line->c_str());
			continue;
		}

		if (entry->ini_namespace == G.user_config && !G.user_config.empty())
			continue;

		//wprintf(L"[WARNING] Ignored entry CommandList sections: %ls - [%ls] @ [%ls]\n", raw_line->c_str(), id, entry->ini_namespace.c_str());
	}

	if (std::distance(begin(scope), end(scope)) != 1) {
		//wprintf(L"[WARNING] Scope unbalanced - [%ls]\n", id);
	}

	pre_command_list->scope = NULL;
	if (post_command_list)
		post_command_list->scope = NULL;
}

CommandListVariable* RegisterGlobalVariable(Globals& G, std::wstring& name, float* fval, VariableFlags flags)
{
	std::pair<CommandListVariables::iterator, bool> inserted = G.command_list_globals.emplace(name, CommandListVariable{ name, *fval, flags });
	if (!inserted.second) {
		return nullptr;
	}

	/*if (flags & VariableFlags::PERSIST)
		persistent_variables.emplace_back(&inserted.first->second);

	if (!fval)
		LogInfo("  global %S\n", name.c_str());
	else
		LogInfo("  global %S=%f\n", name.c_str(), *fval);*/

	return &inserted.first->second;
}

static void ParseConstantsSection(Globals& G)
{
	VariableFlags flags;
	IniSectionVector* section = NULL;
	std::wstring* key, * val, name;
	const wchar_t* name_pos;
	const std::wstring* ini_namespace;

	//LogInfo("[Constants]\n");

	G.command_list_globals.clear();
	//persistent_variables.clear();
	GetIniSection(G, &section, L"Constants");
	size_t write_index = 0;

	for (size_t read_index = 0; read_index < section->size(); ++read_index)
	{
		IniLine& entry = (*section)[read_index];

		key = &entry.first;
		val = &entry.second;
		ini_namespace = &entry.ini_namespace;

		if (!key->empty())
			name = *key;
		else
			name = entry.raw_line;

		for (wchar_t& c : name)
			c = ascii_tolower(c);

		flags = parse_enum_option_string_prefix<const wchar_t*, VariableFlags>
			(VariableFlagNames, name.c_str(), &name_pos);

		if (!(flags & VariableFlags::GLOBAL))
		{
			// Keep Non-Global Entries in their Original Order.
			// Move instead of Copy so the WStrings are Transferred
			// without Allocating/Copying their Contents.
			if (write_index != read_index)
				(*section)[write_index] = std::move(entry);

			++write_index;
			continue;
		}

		name = name_pos;

		if (!valid_variable_name(name)) {
			//wprintf(L"Illegal global variable name: \"%ls\"\n - [Constants] @ [%ls]\n", name.c_str(), ini_namespace->c_str());
			continue;
		}

		if (!ini_namespace->empty())
			name = get_namespaced_var_name_lower(name, ini_namespace);

		float fval = 0.0f;
		if (!val->empty())
		{
			if (!ParseFloatValue(G, L"Constants", key->c_str(), *val, fval, true, ini_namespace))
				continue;
		}

		if (!RegisterGlobalVariable(G, name, &fval, flags)) {
			//wprintf(L"Redeclaration of %ls\n - [Constants] @ [%ls]\n", name.c_str(), ini_namespace->c_str());
			continue;
		}

		// Global Entries are Intentionally not Copied into the Compacted
		// Vector, so they will not be Processed during the Second Pass.
	}

	// Remove the Trailing Entries left behind by the Compacting Pass.
	section->erase(section->begin() + write_index, section->end());
}

const wchar_t* ShaderOverrideIniKeys[] = {
	L"hash",
	L"allow_duplicate_hash",
	L"depth_filter",
	L"partner",
	L"model",
	L"disable_scissor",
	L"filter_index",
	NULL
};

static void ParseShaderOverrideSections(Globals& G)
{
	IniSections::iterator lower, upper, i;
	const wchar_t* id;
	ShaderOverride* shader_override;
	UINT64 hash;
	bool duplicate, found;

	G.mShaderOverrideMap.clear();

	lower = G.ini_sections.lower_bound(std::wstring(L"ShaderOverride"));
	upper = prefix_upper_bound(G.ini_sections, std::wstring(L"ShaderOverride"));
	for (i = lower; i != upper; i++) {
		id = i->first.c_str();


		hash = GetIniHash(G, id, L"Hash", 0, &found);
		if (!found) {
			//wprintf(L"WARNING: Section missing Hash=\n - [%ls]\n", id);
			continue;
		}

		duplicate = !!G.mShaderOverrideMap.count(hash);
		shader_override = &G.mShaderOverrideMap[hash];
		if (!duplicate)
			shader_override->first_ini_section = id;

		// We only care about command list, so just use explicit command list section
		ParseCommandList(G, id, &shader_override->command_list, &shader_override->post_command_list, ShaderOverrideIniKeys);
	}
}

static std::vector<std::wstring> split_string(const std::wstring* str, wchar_t sep)
{
	std::wistringstream tokens(*str);
	std::wstring token;
	std::vector<std::wstring> list;

	while (std::getline(tokens, token, sep))
		list.push_back(token);

	return list;
}

const wchar_t* ShaderRegexIniKeys[] = {
	L"shader_model",
	L"temps",
	L"filter_index",
	NULL
};
static bool parse_shader_regex_section_main(Globals& G, const std::wstring* section_id, ShaderRegexGroup* regex_group)
{
	std::string setting;
	std::vector<std::string> items;

	if (!GetIniStringAndLog(G, section_id->c_str(), L"shader_model", NULL, &setting)) {
		//wprintf(L"[WARNING] RegEx section missing shader_model\n - [%ls]\n", section_id->c_str());
		return false;
	}

	regex_group->ini_section = *section_id;


	ParseCommandList(G, section_id->c_str(), &regex_group->command_list, &regex_group->post_command_list, ShaderRegexIniKeys);
	return true;
}

static ShaderRegexGroup* get_regex_group(Globals& G, std::wstring* regex_id, bool allow_creation)
{
	if (allow_creation)
		return &G.shader_regex_groups[*regex_id];

	try {
		return &G.shader_regex_groups.at(*regex_id);
	}
	catch (std::out_of_range) {
		//wprintf(L"[WARNING] Missing section - [%ls]\n", regex_id->c_str());
		return NULL;
	}
}

static void delete_regex_group(Globals& G, std::wstring* regex_id)
{
	ShaderRegexGroups::iterator i;

	i = G.shader_regex_groups.find(*regex_id);
	
	if (i != G.shader_regex_groups.end())
	{
		auto it = std::find(G.registered_command_lists.begin(), G.registered_command_lists.end(), &i->second.command_list);
		if (it != G.registered_command_lists.end())
			G.registered_command_lists.erase(it);
		it = std::find(G.registered_command_lists.begin(), G.registered_command_lists.end(), &i->second.post_command_list);
		if (it != G.registered_command_lists.end())
			G.registered_command_lists.erase(it);

		i->second.command_list.clear();
		i->second.post_command_list.clear();
	}

	G.shader_regex_groups.erase(i);
}

static void ParseShaderRegexSections(Globals& G)
{
	IniSections::iterator lower, upper, i;
	const std::wstring* section_id;
	std::wstring section_prefix, section_suffix;
	std::vector<std::wstring> subsection_names;
	ShaderRegexGroup* regex_group;
	size_t namespace_endpos = 0;

	G.shader_regex_groups.clear();

	lower = G.ini_sections.lower_bound(std::wstring(L"ShaderRegex"));
	upper = prefix_upper_bound(G.ini_sections, std::wstring(L"ShaderRegex"));
	for (i = lower; i != upper; i++) {
		section_id = &i->first;
		namespace_endpos = get_section_namespace_endpos(G, section_id->c_str());
		section_prefix = section_id->substr(0, namespace_endpos);
		section_suffix = section_id->substr(namespace_endpos);
		subsection_names = split_string(&section_suffix, L'.');
		if (subsection_names.size())
			subsection_names[0] = section_prefix + subsection_names[0];
		else
			subsection_names.push_back(section_prefix);

		regex_group = get_regex_group(G, &subsection_names[0], subsection_names.size() == 1);
		if (!regex_group)
			continue;

		switch (subsection_names.size()) {
		case 1:
			//Only care about command list in main
			if (parse_shader_regex_section_main(G, section_id, regex_group))
				continue;
			break;
		case 2:
			if (!_wcsicmp(subsection_names[1].c_str(), L"Pattern")) {
					continue;
			}
			else if (!_wcsicmp(subsection_names[1].c_str(), L"InsertDeclarations")) {
					continue;
			}
			break;
		case 3:
			if (!_wcsnicmp(subsection_names[1].c_str(), L"Pattern", 7)
				&& !_wcsicmp(subsection_names[2].c_str(), L"Replace")) {
				
					continue;
			}
			break;
		}

		//wprintf(L"Disabling entire shader regex group - [%ls]\n", subsection_names[0].c_str());
		delete_regex_group(G, &subsection_names[0]);
	}
}

#define TEXTURE_OVERRIDE_FUZZY_MATCHES \
	L"match_type", \
	L"match_usage", \
	L"match_bind_flags", \
	L"match_cpu_access_flags", \
	L"match_misc_flags", \
	L"match_byte_width", \
	L"match_stride", \
	L"match_mips", \
	L"match_format", \
	L"match_width", \
	L"match_height", \
	L"match_depth", \
	L"match_array", \
	L"match_msaa", \
	L"match_msaa_quality"

#define TEXTURE_OVERRIDE_DRAW_CALL_MATCHES \
	L"match_first_vertex", \
	L"match_first_index", \
	L"match_first_instance", \
	L"match_vertex_count", \
	L"match_index_count", \
	L"match_instance_count"

const wchar_t* TextureOverrideIniKeys[] = {
	L"hash",
	L"format",
	L"width",
	L"height",
	L"width_multiply",
	L"height_multiply",
	L"override_byte_stride",
	L"override_vertex_count",
	L"uav_byte_stride",
	L"iteration",
	L"filter_index",
	L"expand_region_copy",
	L"deny_cpu_read",
	L"match_priority",
	TEXTURE_OVERRIDE_FUZZY_MATCHES,
	TEXTURE_OVERRIDE_DRAW_CALL_MATCHES,
	NULL
};

const wchar_t* TextureOverrideFuzzyMatchesIniKeys[] = {
	TEXTURE_OVERRIDE_FUZZY_MATCHES,
	NULL
};

static void parse_texture_override_common(Globals& G, const wchar_t* id, TextureOverride* override, bool register_command_lists)
{
	bool found;
	override->priority = GetIniInt(G, id, L"match_priority", 0, &found);
	ParseCommandList(G, id, &override->command_list, &override->post_command_list, TextureOverrideIniKeys, register_command_lists);
}

static bool texture_override_section_has_fuzzy_match_keys(Globals& G, const wchar_t* section)
{
	int i;

	for (i = 0; TextureOverrideFuzzyMatchesIniKeys[i]; i++) {
		if (IniHasKey(G, section, TextureOverrideFuzzyMatchesIniKeys[i]))
			return true;
	}

	return false;
}

static void parse_texture_override_fuzzy_match(Globals& G, const wchar_t* section)
{
	FuzzyMatchResourceDesc* fuzzy;

	fuzzy = new FuzzyMatchResourceDesc(section);

	parse_texture_override_common(G, section, fuzzy->texture_override, true);

	if (!G.mFuzzyTextureOverrides.insert(std::shared_ptr<FuzzyMatchResourceDesc>(fuzzy)).second) {
		//printf("BUG: Unexpected error inserting fuzzy texture override\n");
		//DoubleBeepExit();
	}
}

static void ParseTextureOverrideSections(Globals& G)
{
	// We only care about command list, so just use explicit command list section
	IniSections::iterator lower, upper, i;
	const wchar_t* id;
	TextureOverride* override;
	uint32_t hash;
	bool found;
	std::map<uint32_t, int> max_byte_width_map;


	G.mTextureOverrideMap.clear();
	G.mFuzzyTextureOverrides.clear();
	//InvalidateTextureOverrideCandidates();

	lower = G.ini_sections.lower_bound(std::wstring(L"TextureOverride"));
	upper = prefix_upper_bound(G.ini_sections, std::wstring(L"TextureOverride"));

	for (i = lower; i != upper; i++) {
		id = i->first.c_str();

		hash = (uint32_t)GetIniHash(G, id, L"Hash", 0, &found);
		if (!found) {
			if (texture_override_section_has_fuzzy_match_keys(G, id)) {
				parse_texture_override_fuzzy_match(G, id);
				continue;
			}

			//wprintf(L"WARNING: Section missing Hash= or valid match options - [%ls]\n", id);
			continue;
		}

		if (texture_override_section_has_fuzzy_match_keys(G, id))
		{
			//wprintf(L"WARNING: Cannot use hash= and match options together!\n - [%ls]\n", id);
		}

		G.mTextureOverrideMap[hash].emplace_back();
		override = &G.mTextureOverrideMap[hash].back();
		override->ini_section = id;

		parse_texture_override_common(G, id, override, false);
	}

	for (auto& tolkv : G.mTextureOverrideMap) {
		std::sort(tolkv.second.begin(), tolkv.second.end(), TextureOverrideLess);

		for (TextureOverride& to : tolkv.second) {
			G.registered_command_lists.push_back(&to.command_list);
			G.registered_command_lists.push_back(&to.post_command_list);
		}
	}
}

bool iequals(const std::wstring& a, const std::wstring& b)
{
	if (a.size() != b.size()) return false;

	for (size_t i = 0; i < a.size(); ++i)
		if (std::towlower(a[i]) != std::towlower(b[i]))
			return false;

	return true;
}

const IniLine* find_first_ini_line(
	const std::vector<IniLine>& lines,
	const std::wstring& key,
	const std::wstring& val
)
{
	for (const IniLine& l : lines) {
		if (iequals(l.first, key) && iequals(l.second, val))
			return &l;
	}
	return nullptr;
}

static void RegisterPresetKeyBindings(Globals& G)
{
	// We only care about "condition = " line
	// This has function has been completely modified from the original xxmi lib source code

	IniSections::iterator lower, upper, i;

	CommandListExpression condition;
	std::wstring ini_namespace;
	std::vector<std::wstring> conditions;

	lower = G.ini_sections.lower_bound(std::wstring(L"Key"));
	upper = prefix_upper_bound(G.ini_sections, std::wstring(L"Key"));

	for (i = lower; i != upper; ++i) {
		const wchar_t* section = i->first.c_str();

		conditions = GetIniStringMultipleKeys(G, section, L"Condition");

		if (conditions.empty()) {
			continue;
		}

		for (std::wstring conditionVal : conditions)
		{
			std::wstring sbuf(conditionVal);
			std::transform(sbuf.begin(), sbuf.end(), sbuf.begin(), ::towlower);

			std::wstring ini_namespace;
			get_section_namespace(G, section, &ini_namespace);

			CommandListExpression condition;

			if (!condition.parse(G, &sbuf, &ini_namespace, nullptr)) {
				/*wprintf(
					L"[WARNING] Invalid [Key] condition = \"%ls\" - [%ls] @ [%ls]\n",
					conditionVal.c_str(), section, ini_namespace.c_str()
				);*/

				const IniLine* line = find_first_ini_line(i->second.kv_vec, L"condition", sbuf);

				if (line) {
					G.errored_lines.insert(ErroredLine{ line->full_path, line->line_index, line->raw_line, L"Invalid expression in [Key] section \"condition\"" });
				}
			}
		}
	}
}

const wchar_t* CustomShaderIniKeys[] = {
	L"vs", L"hs", L"ds", L"gs", L"ps", L"cs",
	L"max_executions_per_frame", L"flags",
	L"blend", L"alpha", L"mask",
	L"blend[0]", L"blend[1]", L"blend[2]", L"blend[3]",
	L"blend[4]", L"blend[5]", L"blend[6]", L"blend[7]",
	L"alpha[0]", L"alpha[1]", L"alpha[2]", L"alpha[3]",
	L"alpha[4]", L"alpha[5]", L"alpha[6]", L"alpha[7]",
	L"mask[0]", L"mask[1]", L"mask[2]", L"mask[3]",
	L"mask[4]", L"mask[5]", L"mask[6]", L"mask[7]",
	L"alpha_to_coverage", L"sample_mask",
	L"blend_factor[0]", L"blend_factor[1]",
	L"blend_factor[2]", L"blend_factor[3]",
	L"blend_state_merge",
	L"depth_enable", L"depth_write_mask", L"depth_func",
	L"stencil_enable", L"stencil_read_mask", L"stencil_write_mask",
	L"stencil_front", L"stencil_back", L"stencil_ref",
	L"depth_stencil_state_merge",
	L"fill", L"cull", L"front", L"depth_bias", L"depth_bias_clamp",
	L"slope_scaled_depth_bias", L"depth_clip_enable", L"scissor_enable",
	L"multisample_enable", L"antialiased_line_enable",
	L"rasterizer_state_merge",
	L"topology",
	L"sampler",
NULL
};

static void _EnumerateCustomShaderSections(Globals& G, IniSections::iterator lower, IniSections::iterator upper)
{
	IniSections::iterator i;
	std::wstring shader_id;

	for (i = lower; i != upper; i++) {
		shader_id = i->first;
		std::transform(shader_id.begin(), shader_id.end(), shader_id.begin(), ::towlower);

		G.customShaderSections[shader_id];
	}
}
static void EnumerateCustomShaderSections(Globals& G)
{
	IniSections::iterator lower, upper;

	G.customShaderSections.clear();

	lower = G.ini_sections.lower_bound(std::wstring(L"BuiltInCustomShader"));
	upper = prefix_upper_bound(G.ini_sections, std::wstring(L"BuiltInCustomShader"));
	_EnumerateCustomShaderSections(G, lower, upper);

	lower = G.ini_sections.lower_bound(std::wstring(L"CustomShader"));
	upper = prefix_upper_bound(G.ini_sections, std::wstring(L"CustomShader"));
	_EnumerateCustomShaderSections(G, lower, upper);
}

static void ParseCustomShaderSections(Globals& G)
{
	// We only care about command list, so just use explicit command list section
	ExplicitCommandListSections::iterator i;
	ExplicitCommandListSection* custom_shader_section;
	const std::wstring* section_id;

	for (i = G.customShaderSections.begin(); i != G.customShaderSections.end(); i++) {
		section_id = &i->first;
		custom_shader_section = &i->second;

		ParseCommandList(G, section_id->c_str(), &custom_shader_section->command_list, &custom_shader_section->post_command_list, CustomShaderIniKeys);
	}
}

static void _EnumerateExplicitCommandListSections(Globals& G, IniSections::iterator lower, IniSections::iterator upper)
{
	IniSections::iterator i;
	std::wstring section_id;

	for (i = lower; i != upper; i++) {
		section_id = i->first;
		std::transform(section_id.begin(), section_id.end(), section_id.begin(), ::towlower);

		G.explicitCommandListSections[section_id];
	}
}

static void EnumerateExplicitCommandListSections(Globals& G)
{
	IniSections::iterator lower, upper;

	G.explicitCommandListSections.clear();

	lower = G.ini_sections.lower_bound(std::wstring(L"BuiltInCommandList"));
	upper = prefix_upper_bound(G.ini_sections, std::wstring(L"BuiltInCommandList"));
	_EnumerateExplicitCommandListSections(G, lower, upper);

	lower = G.ini_sections.lower_bound(std::wstring(L"CommandList"));
	upper = prefix_upper_bound(G.ini_sections, std::wstring(L"CommandList"));
	_EnumerateExplicitCommandListSections(G, lower, upper);
}

static void ParseExplicitCommandListSections(Globals& G)
{
	ExplicitCommandListSections::iterator i;
	ExplicitCommandListSection* command_list_section;
	const std::wstring* section_id;

	for (i = G.explicitCommandListSections.begin(); i != G.explicitCommandListSections.end(); i++) {
		section_id = &i->first;
		command_list_section = &i->second;

		ParseCommandList(G, section_id->c_str(), &command_list_section->command_list, &command_list_section->post_command_list, NULL);
	}
}

void LoadConfigFile(Globals& G, const std::wstring& ini_file, const std::wstring& base_path) {

	setlocale(LC_CTYPE, "en_US.UTF-8");

	ParseIniFile(G, ini_file.c_str());

	ParseIncludedIniFiles(G, base_path);

	ParsePersistentSettings(G);

	G.registered_command_lists.clear();

	//This enumerate function cause problem on ini_sections map cannot find the specified section if the namespace(or file path) is non utf8 english
	//But leave it as is, because the original XXMI Lib also have this problem

	EnumerateCustomShaderSections(G);
	EnumerateExplicitCommandListSections(G);
	//EnumeratePresetOverrideSections();

	//Used for parsing expression, so parse resource and constants first
	ParseConstantsSection(G);

	ParseFilterSections(G);
	ParseResourceSections(G);

	// Second pass for the Constants command list:
	G.constants_command_list.clear();
	G.post_constants_command_list.clear();
	ParseCommandList(G, L"Constants", &G.constants_command_list, &G.post_constants_command_list, NULL);

	//Only care about condition line in [Key] sections
	RegisterPresetKeyBindings(G);

	//ParsePresetOverrideSections();
	ParseCustomShaderSections(G);
	ParseExplicitCommandListSections(G);

	ParseShaderOverrideSections(G);

	ParseShaderRegexSections(G);

	ParseTextureOverrideSections(G);

	G.present_command_list.clear();
	G.post_present_command_list.clear();
	ParseCommandList(G, L"Present", &G.present_command_list, &G.post_present_command_list, NULL);

	G.clear_rtv_command_list.clear();
	G.post_clear_rtv_command_list.clear();
	ParseCommandList(G, L"ClearRenderTargetView", &G.clear_rtv_command_list, &G.post_clear_rtv_command_list, NULL);

	G.clear_dsv_command_list.clear();
	G.post_clear_dsv_command_list.clear();
	ParseCommandList(G, L"ClearDepthStencilView", &G.clear_dsv_command_list, &G.post_clear_dsv_command_list, NULL);

	G.clear_uav_uint_command_list.clear();
	G.post_clear_uav_uint_command_list.clear();
	ParseCommandList(G, L"ClearUnorderedAccessViewUint", &G.clear_uav_uint_command_list, &G.post_clear_uav_uint_command_list, NULL);

	G.clear_uav_float_command_list.clear();
	G.post_clear_uav_float_command_list.clear();
	ParseCommandList(G, L"ClearUnorderedAccessViewFloat", &G.clear_uav_float_command_list, &G.post_clear_uav_float_command_list, NULL);

	//PropagateDeferredBindFlags();
	// 
	// Look for:
	//"if" missing "endif"
	//"else" "elif" "else if" missing "if"
	size_t i;

	for (CommandList* command_list : G.registered_command_lists) {
		for (i = 0; i < command_list->commands.size(); ) {
			if (command_list->commands[i]->noop(G, command_list->post, false, false)) {
				command_list->commands.erase(command_list->commands.begin() + i);
				continue;
			}
			i++;
		}
	}
}