# SPDX-License-Identifier: MIT
# Keep the pinned checkout immutable. Replace only the ROM service TU in its
# normal target so its compile definitions/member-pointer ABI stay intact.
function(gcnllr_adapt_dsp_rom target)
  get_target_property(_done "${target}" GCNLLR_DSP_ROM_CONTRACT)
  if(_done)
    return()
  endif()
  get_target_property(_sources "${target}" SOURCES)
  set(_count 0)
  set(_ucodes_count 0)
  set(_ax_count 0)
  set(_adapted_sources)
  foreach(_source IN LISTS _sources)
    if(_source MATCHES "/Core/HW/DSPHLE/UCodes/ROM\\.cpp$")
      # Diagnostic __FILE__ strings must not expose the developer checkout.
      if(CMAKE_CXX_COMPILER_ID MATCHES "^(GNU|Clang|AppleClang)$" AND
         NOT CMAKE_CXX_COMPILER_FRONTEND_VARIANT STREQUAL "MSVC")
        string(REGEX REPLACE "/Source/Core/Core/HW/DSPHLE/UCodes/ROM\\.cpp$" "" _donor_root "${_source}")
        target_compile_options("${target}" PRIVATE
          "-ffile-prefix-map=${_donor_root}=recompcore"
          "-ffile-prefix-map=${CMAKE_BINARY_DIR}=build")
      endif()
      math(EXPR _count "${_count}+1")
      file(READ "${_source}" _rom)
      set(_anchor "u32 Message = 0xFEEE0000 | (mail & 0xFFFF);")
      string(REGEX MATCHALL "u32 Message = 0xFEEE0000" _matches "${_rom}")
      list(LENGTH _matches _n)
      string(FIND "${_rom}" "${_anchor}" _at)
      if(NOT _n EQUAL 1 OR _at EQUAL -1)
        message(FATAL_ERROR "Pinned DSP ROM HLE contract seam changed")
      endif()
      # Official IROM 66f334fe (Adler32 of host u16 image) echoes the CPU
      # mailbox HIGH half, including its published busy bit. Actual AOT and
      # development-interpreter regressions agree; donor HLE echoed LOW.
      # Whole HLE commands retain raw payloads (Zelda's sync is zero). Only
      # ROM's echo observes the high-half busy bit added by low publication.
      string(REPLACE "${_anchor}" "u32 Message = 0xFEEE8000 | (mail >> 16);" _rom "${_rom}")
      string(REPLACE "m_dsphle->SetUCode(ector_crc);"
        "std::fprintf(stderr, \"[native-dsp-hle] task crc=%08x bytes=%u source=%08x\\n\", unsigned(ector_crc), unsigned(m_current_ucode.m_length), unsigned(m_current_ucode.m_ram_address));\n  m_dsphle->SetUCode(ector_crc);" _rom "${_rom}")
      set(_rom "#include <cstdio>\n${_rom}")
      set(_output "${CMAKE_BINARY_DIR}/gcnllr-dsp/adapted/ROM.cpp")
      file(CONFIGURE OUTPUT "${_output}" CONTENT "${_rom}" @ONLY)
      set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${_source}")
      list(APPEND _adapted_sources "${_output}")
    elseif(_source MATCHES "/Core/HW/DSPHLE/UCodes/AX\\.cpp$")
      math(EXPR _ax_count "${_ax_count}+1")
      file(READ "${_source}" _ax)
      set(_anchor "  m_coeffs_checksum = std::nullopt;\n")
      _gcn_dsp_replace(_ax "HLE caller-owned resampling coefficients" "${_anchor}"
        "${_anchor}\n  // No caller coefficients selects the existing linear resampler. Never\n  // discover proprietary data through the process working directory.\n  if (gcnllr_dsp_hle_drom == nullptr) return false;\n  if (gcnllr_dsp_hle_drom_size != raw_coeffs_size) return false;\n  const u32 checksum = Common::HashAdler32(gcnllr_dsp_hle_drom, raw_coeffs_size);\n  if (require_same_checksum && checksum != desired_checksum) return false;\n  std::memcpy(m_coeffs.data(), gcnllr_dsp_hle_drom, raw_coeffs_size);\n  for (auto& coefficient : m_coeffs) coefficient = Common::swap16(coefficient);\n  m_coeffs_checksum = checksum;\n  return true;\n")
      set(_ax "#include <cstdint>\nextern const std::uint8_t* gcnllr_dsp_hle_drom;\nextern std::uint32_t gcnllr_dsp_hle_drom_size;\n${_ax}")
      set(_output "${CMAKE_BINARY_DIR}/gcnllr-dsp/adapted/AX.cpp")
      file(CONFIGURE OUTPUT "${_output}" CONTENT "${_ax}" @ONLY)
      set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${_source}")
      list(APPEND _adapted_sources "${_output}")
    elseif(_source MATCHES "/Core/HW/DSPHLE/UCodes/UCodes\\.cpp$")
      math(EXPR _ucodes_count "${_ucodes_count}+1")
      file(READ "${_source}" _ucodes)
      # NextUCodeInfo has ABI padding after iram_startpc. Serializing the
      # aggregate leaks allocator bytes into snapshots and peer digests.
      # Current-build state has no backward-format compatibility contract.
      _gcn_dsp_replace(_ucodes "HLE upload state fields" "  p.Do(m_next_ucode);"
        "  p.Do(m_next_ucode.mram_dest_addr);\n  p.Do(m_next_ucode.mram_size);\n  p.Do(m_next_ucode.mram_dram_addr);\n  p.Do(m_next_ucode.iram_mram_addr);\n  p.Do(m_next_ucode.iram_size);\n  p.Do(m_next_ucode.iram_dest);\n  p.Do(m_next_ucode.iram_startpc);\n  p.Do(m_next_ucode.dram_mram_addr);\n  p.Do(m_next_ucode.dram_size);\n  p.Do(m_next_ucode.dram_dest);")
      set(_anchor "  default:\n    if (wii)")
      string(FIND "${_ucodes}" "${_anchor}" _at)
      if(_at EQUAL -1)
        message(FATAL_ERROR "Pinned DSP unknown-ucode seam changed")
      endif()
      string(REPLACE "${_anchor}" "  default:\n    gcn_dsp_hle_unknown_task();\n    throw std::runtime_error(\"Unsupported DSP HLE microcode; original firmware handover is not linked\");\n    if (wii)" _ucodes "${_ucodes}")
      set(_ucodes "#include <stdexcept>\nextern \"C\" void gcn_dsp_hle_unknown_task(void);\n${_ucodes}")
      set(_output "${CMAKE_BINARY_DIR}/gcnllr-dsp/adapted/UCodes.cpp")
      file(CONFIGURE OUTPUT "${_output}" CONTENT "${_ucodes}" @ONLY)
      set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${_source}")
      list(APPEND _adapted_sources "${_output}")
    else()
      list(APPEND _adapted_sources "${_source}")
    endif()
  endforeach()
  if(NOT _count EQUAL 1)
    message(FATAL_ERROR "Expected exactly one pinned DSP ROM service source")
  endif()
  if(NOT _ucodes_count EQUAL 1)
    message(FATAL_ERROR "Expected exactly one pinned DSP microcode factory")
  endif()
  if(NOT _ax_count EQUAL 1)
    message(FATAL_ERROR "Expected exactly one pinned AX coefficient loader")
  endif()
  set_property(TARGET "${target}" PROPERTY SOURCES "${_adapted_sources}")
  set_property(TARGET "${target}" PROPERTY GCNLLR_DSP_ROM_CONTRACT "official-rom-strict-ucode-caller-drom-v5")
endfunction()
