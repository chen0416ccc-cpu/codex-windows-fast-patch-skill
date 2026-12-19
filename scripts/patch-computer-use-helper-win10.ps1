[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [string]$HelperPath,
  [string]$CodexHome = (Join-Path $env:USERPROFILE '.codex'),
  [switch]$Install,
  [switch]$Rollback,
  [switch]$ComputeCandidateHash,
  [switch]$WindowCapture
)

$ErrorActionPreference = 'Stop'
$LogPrefix = '[codex-cua-win10-screenshot-helper]'

$PatchProfiles = @(
  [ordered]@{
    Name = '@oai/sky 0.4.20 helper F2B2F56F / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.707.12708.0'
    SkyVersion = '0.4.20'
    OriginalSha256 = 'F2B2F56FCD1699B0FA32DEC3214A56A1D36B937A2ECF58CC822AB4A904551E03'
    PatchedSha256 = '71A13CBC4BB333F0707D2311C99DBA54D8B24D1BBB9F7CE25C3B9386577FFDDA'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x000BB5D1
        OriginalHex = '4889c689d3eb4f'
        PatchedHex = 'e97d0000009090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000BFA4F
        OriginalHex = '0f85c3340000'
        PatchedHex = '0f85a6340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000BFA60
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x0012C94E
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15610f00004885c074104889c1ff15330e000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff150b0c0000488b4c2428e82d30f9ffff15eb0b0000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0013C050
        OriginalHex = '0c060c4001000000'
        PatchedHex = '4ed5124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.5.2 helper 2C4CAC16 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.721.4979.0'
    SkyVersion = '0.5.2'
    OriginalSha256 = '2C4CAC168200520C2752058177EA9FE7D1CCF9A26B7287DDDFF669D41CA9AF16'
    PatchedSha256 = 'D816B14A80370697380BA702863DA9528AA5B73ED34C2B189ACE2BF9E103BEFF'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x000BC7C1
        OriginalHex = '4889c689d3eb4f'
        PatchedHex = 'e97d0000009090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000C0C3F
        OriginalHex = '0f85c3340000'
        PatchedHex = '0f85a6340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000C0C50
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x0012DF37
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15980900004885c074104889c1ff15a208000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff1502060000488b4c2428e8342cf9ffff1502060000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0013D918
        OriginalHex = 'fc170c4001000000'
        PatchedHex = '37eb124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.6 helper BE488E66 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.803.10989.0'
    SkyVersion = '0.6.6'
    OriginalSha256 = 'BE488E66C38E12FA46850EE48C1F5E44ECDB0A3A64042E064E3A1A1DA286AC42'
    PatchedSha256 = '34D6EB4F23630AD6E7211898AA7678472C9ED7ACFD972C78B7D9E575A1C5C640'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x00047E01
        OriginalHex = '4889c34189d6eb50'
        PatchedHex = 'e980000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004CF86
        OriginalHex = '0f85f5340000'
        PatchedHex = '0f85d8340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004CF97
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x0014868F
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15281200004885c074104889c1ff156211000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15220f0000488b4c2428e82348f0ffff151a0f0000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0014B128
        OriginalHex = '43db044001000000'
        PatchedHex = '8f92144001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.16 helper E40BE614 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.814.5167.0'
    SkyVersion = '0.6.16'
    OriginalSha256 = 'E40BE6145157885F0E155A4247DF3B64BD5D3455A04E276503B0E2821B3EA39E'
    PatchedSha256 = 'F35CA6D89959EDEFB4DF46A5ECC6202091AB3C63E885E6CD6CF9824D92B66EB7'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x00047E01
        OriginalHex = '4889c34189d6eb50'
        PatchedHex = 'e980000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004CF86
        OriginalHex = '0f85f5340000'
        PatchedHex = '0f85d8340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004CF97
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x001486AF
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15081200004885c074104889c1ff154211000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15020f0000488b4c2428e80348f0ffff15fa0e0000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0014B128
        OriginalHex = '43db044001000000'
        PatchedHex = 'af92144001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.16 helper BEB498C2 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.814.5517.0'
    SkyVersion = '0.6.16-202608171739-pr-1311460-c66628846294'
    OriginalSha256 = 'BEB498C287889D807DCCB0E1FAD8A39ED9BE6BDF084D10313B5D52BA26C1E370'
    PatchedSha256 = 'AF7D14EE6E2B850E06798EC14117D29F1C839DB5C135A7F515DE37074DB66A23'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x00047E01
        OriginalHex = '4889c34189d6eb50'
        PatchedHex = 'e980000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004CF86
        OriginalHex = '0f85f5340000'
        PatchedHex = '0f85d8340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004CF97
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x001486AF
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15081200004885c074104889c1ff154211000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15020f0000488b4c2428e80348f0ffff15fa0e0000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0014B128
        OriginalHex = '43db044001000000'
        PatchedHex = 'af92144001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.17 helper 29D5E113 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.818.2872.0'
    SkyVersion = '0.6.17-202608171537-pr-1300023-7efba775c041'
    OriginalSha256 = '29D5E113A5D24A1DD3F3CCA4245CE5AE82A56E88AF5AFCD8E0AE4CC2E5C94992'
    PatchedSha256 = 'DC83663FBF8DEF6749296B84EAE66054D2C07530CC42A87CA4503ECF86AD3767'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x00047E01
        OriginalHex = '4889c34189d6eb50'
        PatchedHex = 'e980000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004CF86
        OriginalHex = '0f85f5340000'
        PatchedHex = '0f85d8340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004CF97
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x001486AF
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15081200004885c074104889c1ff154211000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15020f0000488b4c2428e80348f0ffff15fa0e0000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0014B128
        OriginalHex = '43db044001000000'
        PatchedHex = 'af92144001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.17 helper DB8F4486 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.818.3698.0'
    SkyVersion = '0.6.17-202608171537-pr-1300023-7efba775c041'
    OriginalSha256 = 'DB8F4486D527C91B80266FAF77FDC38266B1D3960EFBBA35D0A6AAB4CAAF6AEE'
    PatchedSha256 = '6495168DC16A35CDC33230E6512D64E660B56D13E99FE239426D228B9F86E157'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x00047E01
        OriginalHex = '4889c34189d6eb50'
        PatchedHex = 'e980000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004CF86
        OriginalHex = '0f85f5340000'
        PatchedHex = '0f85d8340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004CF97
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x001486AF
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15081200004885c074104889c1ff154211000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15020f0000488b4c2428e80348f0ffff15fa0e0000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0014B128
        OriginalHex = '43db044001000000'
        PatchedHex = 'af92144001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.17 helper D967386B / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.818.8289.0'
    SkyVersion = '0.6.17-202608171537-pr-1300023-7efba775c041'
    OriginalSha256 = 'D967386B8943355017B7CFC1044A6F39AF41A38A3731088C4191123CE7F86018'
    PatchedSha256 = 'B43B12A8A23BE7CED3CCB64C56CC6885A483DBD482891116AB78C35CC3ACFB30'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x00047E01
        OriginalHex = '4889c34189d6eb50'
        PatchedHex = 'e980000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004CF86
        OriginalHex = '0f85f5340000'
        PatchedHex = '0f85d8340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004CF97
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x001486AF
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15081200004885c074104889c1ff154211000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15020f0000488b4c2428e80348f0ffff15fa0e0000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0014B128
        OriginalHex = '43db044001000000'
        PatchedHex = 'af92144001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.17 helper 4319D3A2 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.818.5229.0'
    SkyVersion = '0.6.17-202608171537-pr-1300023-7efba775c041'
    OriginalSha256 = '4319D3A23F6B21370205425203BD46E76E7F3BB7EA5AC263851DCC5B8727AAE5'
    PatchedSha256 = '338D32A33BB7C034FEBCA79D23EF2337BCCE1CC9741784C1C11CE64F3A508368'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x00047E01
        OriginalHex = '4889c34189d6eb50'
        PatchedHex = 'e980000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004CF86
        OriginalHex = '0f85f5340000'
        PatchedHex = '0f85d8340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004CF97
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x001486AF
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15081200004885c074104889c1ff154211000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15020f0000488b4c2428e80348f0ffff15fa0e0000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0014B128
        OriginalHex = '43db044001000000'
        PatchedHex = 'af92144001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.17 helper 4250FF66 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.818.4152.0'
    SkyVersion = '0.6.17-202608171537-pr-1300023-7efba775c041'
    OriginalSha256 = '4250FF66B8EE598931DBE782E1CC76133FBE7650CCE225C4FC232155F7054350'
    PatchedSha256 = 'F4408E2C59F037D8B96ADAF3DE48846DB2921A9F007BC3CCAE34C1407A609ACC'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x00047E01
        OriginalHex = '4889c34189d6eb50'
        PatchedHex = 'e980000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004CF86
        OriginalHex = '0f85f5340000'
        PatchedHex = '0f85d8340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004CF97
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x001486AF
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15081200004885c074104889c1ff154211000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15020f0000488b4c2428e80348f0ffff15fa0e0000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0014B128
        OriginalHex = '43db044001000000'
        PatchedHex = 'af92144001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.11 helper 7A95D14E / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.810.7004.0'
    SkyVersion = '0.6.11'
    OriginalSha256 = '7A95D14EBF992955D8AB8E6C57A75545ED7D18E864B0F5C1B9FE7F47685BD897'
    PatchedSha256 = 'E84A4ECB473CF9D3B4B65BB27A298DE6602AD8A1A11B21EE0BA7BC9209FE4DA9'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x00047E01
        OriginalHex = '4889c34189d6eb50'
        PatchedHex = 'e980000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004CF86
        OriginalHex = '0f85f5340000'
        PatchedHex = '0f85d8340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004CF97
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x0014868F
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15281200004885c074104889c1ff156211000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15220f0000488b4c2428e82348f0ffff151a0f0000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0014B128
        OriginalHex = '43db044001000000'
        PatchedHex = '8f92144001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.11 helper DE07F17A / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.810.6296.0'
    SkyVersion = '0.6.11'
    OriginalSha256 = 'DE07F17A7206588687A8F722E4EBFC5A4FB1BD87F91DF2C60BB5C777C6D5CDCD'
    PatchedSha256 = '40530E628C91EF510F81A02FD3394C18E0D322C3D68D4A0277F0B0C56A2D43CC'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x00047E01
        OriginalHex = '4889c34189d6eb50'
        PatchedHex = 'e980000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004CF86
        OriginalHex = '0f85f5340000'
        PatchedHex = '0f85d8340000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004CF97
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x0014868F
        OriginalHex = ('cc' + (('00' * 174) -join ''))
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15281200004885c074104889c1ff156211000031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15220f0000488b4c2428e82348f0ffff151a0f0000488b4c2428488b01ff501031c04883c438c3c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0014B128
        OriginalHex = '43db044001000000'
        PatchedHex = '8f92144001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.23 helper 8423CA8C / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.820.10647.0'
    SkyVersion = '0.6.23-202608251207-pr-1350514-1bc5ee2d44ce'
    OriginalSha256 = '8423CA8C5B75BD2ADCDC0E0BB0242A8F5422D16E12505753E84728D4A112458F'
    PatchedSha256 = 'E7C020B3451F6F2EF300D725A6B2AFC45A223A07C87D6D053B93BF3B28F0B661'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D71A
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004133E
        OriginalHex = '0f8543310000'
        PatchedHex = '0f8525310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004134F
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x0011EF20
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff1507d404004885c074104889c1ff15c1d3040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff1501d30400488b4c2428e85823f2ffff15f9d20400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x00124C10
        OriginalHex = '091f044001000000'
        PatchedHex = '20fb114001000000'
      }
    )
  },
  # 0.6.24's helper is the 0.6.23 binary re-signed: every section body is
  # byte-identical and only the COFF timestamp (0x88..0x8A) and the optional
  # header checksum (0xD8..0xD9) differ, so all five regions carry over at the
  # same offsets with the same bytes. Only the whole-file hashes change.
  [ordered]@{
    Name = '@oai/sky 0.6.24 helper DE3696C0 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.825.3734.0'
    SkyVersion = '0.6.24-premerge-pr-1369830-395ab116910c'
    OriginalSha256 = 'DE3696C0E35CB4A00A77F284779E03FBED6B46D9EE00CA261D2B467064A3D149'
    PatchedSha256 = '1AB5261A714BDD10BCE038319A4668E366B679691A746B569731ED994FAC80E3'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D71A
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004133E
        OriginalHex = '0f8543310000'
        PatchedHex = '0f8525310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004134F
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x0011EF20
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff1507d404004885c074104889c1ff15c1d3040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff1501d30400488b4c2428e85823f2ffff15f9d20400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x00124C10
        OriginalHex = '091f044001000000'
        PatchedHex = '20fb114001000000'
      }
    )
  },
  # Desktop 26.825.4187.0 ships a third binary reporting the same 0.6.24 sky
  # version string. It is the DE3696C0 helper re-signed: all nine section
  # bodies are byte-identical and the whole file differs in only two bytes,
  # the optional-header checksum at 0xD8..0xD9. The five regions therefore
  # carry over at the same offsets with the same bytes; only the whole-file
  # hashes change. This is why a profile is keyed on the complete helper
  # SHA-256 and never on the reported version.
  [ordered]@{
    Name = '@oai/sky 0.6.24 helper 4DB7B670 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.825.4187.0'
    SkyVersion = '0.6.24-premerge-pr-1369830-395ab116910c'
    OriginalSha256 = '4DB7B6709F5B6DB2AE6DF60A1BDE026CF8A3582EEB616AF6B6529150E11B5CE1'
    PatchedSha256 = '986AA8DC4F6B2DC0A9551617120AF82915EC42C9F745BDE5F474EEB44A6ACCBD'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D71A
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004133E
        OriginalHex = '0f8543310000'
        PatchedHex = '0f8525310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004134F
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x0011EF20
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff1507d404004885c074104889c1ff15c1d3040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff1501d30400488b4c2428e85823f2ffff15f9d20400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x00124C10
        OriginalHex = '091f044001000000'
        PatchedHex = '20fb114001000000'
      }
    )
  },
  # Desktop 26.825.5331.0 ships a fourth binary reporting the same 0.6.24 sky
  # version string. It is the 4DB7B670 helper re-signed: the 400-byte section
  # table is byte-identical, all nine sections that carry raw data have identical
  # bodies (.bss has none), and even the COFF timestamp is unchanged. The 1964
  # differing whole-file bytes are fully accounted for by the optional-header
  # checksum (2 bytes at 0xD8..0xD9, 0x00173283 -> 0x0017A30C) plus the
  # Authenticode certificate table (1962 bytes, last difference at 0x00170D2C);
  # zero bytes differ outside those two areas. All five regions verified present
  # at the same offsets with the same original bytes, so they carry over
  # unchanged and only the whole-file hashes move.
  [ordered]@{
    Name = '@oai/sky 0.6.24 helper 9BAB6E1B / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.825.5331.0'
    SkyVersion = '0.6.24-premerge-pr-1369830-395ab116910c'
    OriginalSha256 = '9BAB6E1B59D31D97530F2F6681DAEF76E39C7AD0836147C6E0B55A9B47A33EBF'
    PatchedSha256 = 'B86B1FCB9EBD7184526AF49D40333FDA02F774FA62E0E9A3528BA5F87EB68AB7'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D71A
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004133E
        OriginalHex = '0f8543310000'
        PatchedHex = '0f8525310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004134F
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x0011EF20
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff1507d404004885c074104889c1ff15c1d3040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff1501d30400488b4c2428e85823f2ffff15f9d20400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x00124C10
        OriginalHex = '091f044001000000'
        PatchedHex = '20fb114001000000'
      }
    )
  },
  # Desktop 26.825.6671.0 ships a fifth binary reporting the same 0.6.24 sky
  # version string. It is the 9BAB6E1B helper re-signed: the 400-byte section
  # table is byte-identical, all nine sections that carry raw data have identical
  # bodies (.bss has none), and the COFF timestamp is unchanged (0x6A8F8FF4). The
  # 4225 differing whole-file bytes are fully accounted for by the optional-header
  # checksum (2 bytes at 0xD8..0xD9, 0x0017A30C -> 0x0017D62D) plus the
  # Authenticode certificate table (4223 bytes, last difference at 0x00170D2C);
  # zero bytes differ outside those two areas. All five regions verified present
  # at the same offsets with the same original bytes, so they carry over
  # unchanged and only the whole-file hashes move.
  [ordered]@{
    Name = '@oai/sky 0.6.24 helper 3B60A7E0 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.825.6671.0'
    SkyVersion = '0.6.24-premerge-pr-1369830-395ab116910c'
    OriginalSha256 = '3B60A7E0746C9FCEEBC3E0735C33BF97734B4B2AA04E0ED030201251E48D1BB6'
    PatchedSha256 = '8B09F9EFD541E059D6611B0D00C6984A2ACF19971B45F292DF3EE13F746009D7'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D71A
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x0004133E
        OriginalHex = '0f8543310000'
        PatchedHex = '0f8525310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x0004134F
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x0011EF20
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff1507d404004885c074104889c1ff15c1d3040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff1501d30400488b4c2428e85823f2ffff15f9d20400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x00124C10
        OriginalHex = '091f044001000000'
        PatchedHex = '20fb114001000000'
      }
    )
  },
  # Desktop 26.831.1445.0 ships @oai/sky 0.6.26. Unlike the three 0.6.24
  # binaries above this is a genuine recompile, not a re-signed clone: the file
  # grew 38912 bytes, all five region bodies moved, and the section table
  # differs. Every value below was re-derived against this binary rather than
  # carried over:
  #   optional-border-interface  0x0003D71A -> 0x0003D7AC (+0x92). Same eight
  #     original bytes. The QueryInterface(IGraphicsCaptureSession3) failure arm
  #     still sits 0x20 bytes short of the success continuation, so the rel32
  #     stays 0x6F: jmp 0x14003E420 (mov rax,[r12]) skipping the
  #     "SetIsBorderRequired failed" report at 0x14003E400.
  #   frame-arrived-busy-return  0x0004133E -> 0x000413D0 (+0x92), but its
  #     target did not shift by the same amount, so the rel32 was recomputed
  #     from the two landing sites instead of adjusted: the contended
  #     "mov rcx,rsi / call 0x1400C8D60 / jmp back" block is at 0x140045131 and
  #     the S_OK epilogue (xor eax,eax / restore xmm6 / pops / ret) at
  #     0x140045113, so 0x315B -> 0x313D.
  #   frame-arrived-once-flag    busy-return + 0x11, unchanged 740d -> eb0d.
  #   mta-worker-wrapper         this build has exactly one free run of 169+
  #     bytes in its only executable section: the .text tail pad at raw
  #     0x001266F0 / rva 0x001272F0, 272 bytes. The blob is placed 0x100-aligned
  #     at rva 0x00127300. That is past .text VirtualSize (0x001262F8) but
  #     inside SizeOfRawData (0x00126400); reading a live process at that RVA
  #     returns the blob, so the loader maps the whole raw section and no
  #     section-header edit is needed. The four ff15 thunks were re-resolved by
  #     name from the import directory (CreateThread 0x177018, CloseHandle
  #     0x176FD8, RoInitialize 0x176F30, RoUninitialize 0x176F38) and the e8
  #     retargeted to the original handler at 0x140041F9B; the lea r8,[rip+0x49]
  #     is blob-relative and unchanged.
  #   frame-arrived-vtable       0x00124C10 -> 0x0012C4B8, unique 8-byte slot
  #     holding 0x140041F9B, replaced with the wrapper VA 0x140127300.
  # Verified on the real binary before install: the unpatched helper answers
  # get_window_state with "SetIsBorderRequired failed ... (0x80004002)" while a
  # scratch copy carrying these five regions returns a decodable JPEG, and ten
  # back-to-back captures ran 28-43 ms each with no deadlock.
  [ordered]@{
    Name = '@oai/sky 0.6.26 helper 7D9EB53D / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.831.1445.0'
    SkyVersion = '0.6.26'
    OriginalSha256 = '7D9EB53D9C7C6AFFD05443227C9D93720B9FBD7EADF9B98D7A83D28703ACA95D'
    PatchedSha256 = '79EF9E7971E3B7BBF0FFFA6D096107196F08F008BF70D73E9141D96991748228'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D7AC
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000413D0
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000413E1
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x00126700
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15d7fc04004885c074104889c1ff1589fc040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15a9fb0400488b4c2428e80aacf1ffff15a1fb0400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0012C4B8
        OriginalHex = '9b1f044001000000'
        PatchedHex = '0073124001000000'
      }
    )
  },
  # Desktop 26.831.2377.0 ships the same sky code re-signed under a prerelease
  # version string: 0.6.26-premerge-pr-1403760-d558d5ad5c81. Because profile
  # selection requires SkyVersion equality, the 0.6.26 entry above cannot serve
  # it even though the machine code is the same, so this entry exists purely to
  # carry the new hash pair and the new version string.
  #
  # Same-code proof, run before adding this entry rather than assumed from the
  # equal file size (both are 1549616 bytes): all ten sections compare
  # byte-identical over their whole SizeOfRawData spans (.text .data .rdata
  # .pdata .xdata .bss .idata .CRT .tls .reloc, body_diff=0 each) and the section
  # table itself is identical field for field. The 2585 differing bytes fall in
  # exactly two places -- the PE checksum at raw 0x88 / 0xD8, and the Authenticode
  # and debug-stamp area past .reloc's raw end (0x176800 onward). All five region
  # bodies still read their expected OriginalHex at the same offsets, so every
  # offset and both hex strings are reused verbatim from the entry above.
  [ordered]@{
    Name = '@oai/sky 0.6.26-premerge-pr-1403760 helper 52928CCC / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.831.2377.0'
    SkyVersion = '0.6.26-premerge-pr-1403760-d558d5ad5c81'
    OriginalSha256 = '52928CCCDECCFC245661733E5903335642AEC1726A6DA4B3A8A8E683805A2769'
    PatchedSha256 = '0680CEBCA4C7EB49783578BAEA42DDD0B620379EC2AAA3A4DEBC8FA21BFB832A'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D7AC
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000413D0
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000413E1
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x00126700
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15d7fc04004885c074104889c1ff1589fc040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15a9fb0400488b4c2428e80aacf1ffff15a1fb0400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0012C4B8
        OriginalHex = '9b1f044001000000'
        PatchedHex = '0073124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.26 helper 71BAEAFD / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.901.1978.0'
    SkyVersion = '0.6.26'
    OriginalSha256 = '71BAEAFD97639C170BA2954DFBF6677B6C30171E570C8105290265705C86E102'
    PatchedSha256 = '06EBD6D68DF7CF3D3DAB02BD8D886D49D9D181949986DDF2F567A947F75C3A13'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D7AC
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000413D0
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000413E1
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x00126700
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15d7fc04004885c074104889c1ff1589fc040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15a9fb0400488b4c2428e80aacf1ffff15a1fb0400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0012C4B8
        OriginalHex = '9b1f044001000000'
        PatchedHex = '0073124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.26 helper 243F203E / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.901.2854.0'
    SkyVersion = '0.6.26'
    OriginalSha256 = '243F203ED85CDA954A12872A0214FF8D43FD09F265AAE172D96AF1A1C1BBFF6B'
    PatchedSha256 = 'C62CBDCC42EF6238CD96FD123246D7D820DA2EA341FD63B9F1890B124A530B40'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D7AC
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000413D0
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000413E1
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x00126700
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15d7fc04004885c074104889c1ff1589fc040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15a9fb0400488b4c2428e80aacf1ffff15a1fb0400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0012C4B8
        OriginalHex = '9b1f044001000000'
        PatchedHex = '0073124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.26 helper 06EBD6D6 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.901.4073.0'
    SkyVersion = '0.6.26'
    OriginalSha256 = '06EBD6D68DF7CF3D3DAB02BD8D886D49D9D181949986DDF2F567A947F75C3A13'
    PatchedSha256 = '06EBD6D68DF7CF3D3DAB02BD8D886D49D9D181949986DDF2F567A947F75C3A13'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D7AC
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000413D0
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000413E1
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x00126700
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15d7fc04004885c074104889c1ff1589fc040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15a9fb0400488b4c2428e80aacf1ffff15a1fb0400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0012C4B8
        OriginalHex = '9b1f044001000000'
        PatchedHex = '0073124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.26 helper 6DDFB6A8 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.901.4073.0'
    SkyVersion = '0.6.26'
    OriginalSha256 = '6DDFB6A81089954C2FC32ECD14A7B25BFB1164711C89A43D5A745BA28CFAE27F'
    PatchedSha256 = '663981ACAE0893442F02376EA7090ED1CCBD4E42B3B6178E21926AA87BF0F418'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D7AC
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000413D0
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000413E1
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x00126700
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15d7fc04004885c074104889c1ff1589fc040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15a9fb0400488b4c2428e80aacf1ffff15a1fb0400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0012C4B8
        OriginalHex = '9b1f044001000000'
        PatchedHex = '0073124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.26 helper 7A2C7F70 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.901.5280.0'
    SkyVersion = '0.6.26'
    OriginalSha256 = '7A2C7F7052EF2A8FA8B2BEF692DFA980F26392D19C64720AA42C9F4C9F480FAE'
    PatchedSha256 = 'E67E847ED5D12FCD5480B9E03E00FD8F05E108A82A7A6B24FDA84D7B40110B9C'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D7AC
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000413D0
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000413E1
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x00126700
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15d7fc04004885c074104889c1ff1589fc040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15a9fb0400488b4c2428e80aacf1ffff15a1fb0400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0012C4B8
        OriginalHex = '9b1f044001000000'
        PatchedHex = '0073124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.26 helper 935D23E1 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.901.6511.0'
    SkyVersion = '0.6.26'
    OriginalSha256 = '935D23E1DB9B0D5C492662ACAB9EBD4A8B96BCCD0DBB48C55A24E497CA79F8F3'
    PatchedSha256 = '93866B85718EBEFC0C661CBE69A60B80C51133383070808352105DF615ADA98D'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D7AC
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000413D0
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000413E1
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x00126700
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15d7fc04004885c074104889c1ff1589fc040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15a9fb0400488b4c2428e80aacf1ffff15a1fb0400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0012C4B8
        OriginalHex = '9b1f044001000000'
        PatchedHex = '0073124001000000'
      }
    )
  },
  # Desktop 26.908.4834.0 ships @oai/sky 0.6.32. The whole binary is
  # 1549616 bytes and all five guarded region
  # bodies read their expected OriginalHex at the exact 0.6.26 offsets
  # (0x0003D7AC / 0x000413D0 / 0x000413E1 / 0x00126700 / 0x0012C4B8). The
  # wrapper blob at VA 0x140127300 resolves to the original FrameArrived
  # callback at 0x140041F9B and the same four IAT thunks (CreateThread
  # 0x177018, CloseHandle 0x176FD8, RoInitialize 0x176F30,
  # RoUninitialize 0x176F38), so every offset and hex string is reused verbatim
  # from the 0.6.26 entries; only the whole-file hashes and version string move.
  [ordered]@{
    Name = '@oai/sky 0.6.32 helper BAD605EF / Windows 10 screenshot backend'
    # Exact hashes and guarded regions are checked; Windows 10 capture acceptance is pending.
    ValidatedDesktopVersion = $null
    SkyVersion = '0.6.32'
    OriginalSha256 = 'BAD605EF7A800D2E2EBE2D9205DB6F9AB73EF193524392F5CAA1FA2E1A0DAE2C'
    PatchedSha256 = '977D265B145232BA30B2916D8DED6D9B30037A084CF8A90EBBEDACEC91FCBEAC'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D7AC
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000413D0
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000413E1
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x00126700
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15d7fc04004885c074104889c1ff1589fc040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15a9fb0400488b4c2428e80aacf1ffff15a1fb0400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0012C4B8
        OriginalHex = '9b1f044001000000'
        PatchedHex = '0073124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.1 helper B49B8682 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.917.6896.0'
    SkyVersion = '0.7.1'
    OriginalSha256 = 'B49B868226C9EB6AB0C1A00903F7B3C7188F5ECC8C59A23488F83DC6DDF1EBC4'
    PatchedSha256 = '53B9DC200AFA8A1227A93F43BB5BB52EA69734BCE831339A33531762FF0AD785'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x3d82d
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x41451
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x41462
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x126778
        OriginalHex = (('00' * 132) -join '')
        PatchedHex = '536a006a004883ec20515b488b5108f00fba6a10087227488b01ff500831c931d24c8d05350000004989d9ff156ffc04004885c074104891ff1522fc040031c04883c4305bc3488b4308c64011005359488b01ff5010b805400080ebe3534883ec30515b6a0159ff154bfb04005359e830acf1ffff1546fb04005359488b01ff5010ebba'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c4c8
        OriginalHex = '1c20044001000000'
        PatchedHex = '7873124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.26 helper 4A87D459 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.903.8094.0'
    SkyVersion = '0.6.26'
    OriginalSha256 = '4A87D45924EB67BB0D300F6D8539090BB6EC36AF4143B04DA5F0E6F5A0BE90DC'
    PatchedSha256 = '8D791666A9E45336CBAA0E706BA916E8D1266682473199F38A2F65CCB673CC02'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D7AC
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000413D0
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000413E1
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x00126700
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15d7fc04004885c074104889c1ff1589fc040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15a9fb0400488b4c2428e80aacf1ffff15a1fb0400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0012C4B8
        OriginalHex = '9b1f044001000000'
        PatchedHex = '0073124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.6.26 helper 84B38D77 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.903.9818.0'
    SkyVersion = '0.6.26'
    OriginalSha256 = '84B38D77587AD0C19E7C19ABB7E691A343897570A123728D2DBBB1147C0C39CD'
    PatchedSha256 = 'F4D65FED22A1B9E46F1F3085F55B360430462010B7A530BB9BC10CF7A2A78180'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x0003D7AC
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x000413D0
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x000413E1
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x00126700
        OriginalHex = (('00' * 169) -join '')
        PatchedHex = '4883ec3848894c24304c8b510831c0b201f0410fb052117536488b01ff500831c931d24c8d05490000004c8b4c2430488364242000488364242800ff15d7fc04004885c074104889c1ff1589fc040031c04883c438c3488b4c2430488b4108c6401100488b01ff5010b8054000804883c438c34883ec3848894c2428b901000000ff15a9fb0400488b4c2428e80aacf1ffff15a1fb0400488b4c2428488b01ff501031c04883c438c3'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x0012C4B8
        OriginalHex = '9b1f044001000000'
        PatchedHex = '0073124001000000'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.1 helper D09A2F3F / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.915.4065.0'
    SkyVersion = '0.7.1'
    OriginalSha256 = 'D09A2F3F4C144BE9C180509F5CD67D60F4B0B6FBB62E0F5A1EE131F4B653C512'
    PatchedSha256 = 'F406A337F4EA6D794DB2E804DFBE880CE06BF8FBAEC565212411474D02E9545D'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x3d82d
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x41451
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x41462
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x126778
        OriginalHex = (('00' * 132) -join '')
        PatchedHex = '536a006a004883ec20515b488b5108f00fba6a10087227488b01ff500831c931d24c8d05350000004989d9ff156ffc04004885c074104891ff1522fc040031c04883c4305bc3488b4308c64011005359488b01ff5010b805400080ebe3534883ec30515b6a0159ff154bfb04005359e830acf1ffff1546fb04005359488b01ff5010ebba'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c4c8
        OriginalHex = '1c20044001000000'
        PatchedHex = '7873124001000000'
      }
    )
  },
  # Desktop 26.917.9434.0 re-signs the D09A2F3F code again: all ten section headers and
  # raw section bodies are byte-identical; only the PE CheckSum (2 bytes) and 4,232
  # certificate-overlay bytes differ, so the five guarded regions carry over unchanged.
  [ordered]@{
    Name = '@oai/sky 0.7.1 helper 9493AF2C / Windows 10 screenshot backend'
    # Exact hashes and guarded regions are checked; Windows 10 capture acceptance is pending.
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.1'
    OriginalSha256 = '9493AF2CEBD3C11E2E38CE692F6CCD8E00F4320BDBBCF14F242D036A9736635F'
    PatchedSha256 = 'AA7DA8D22911398790EED442A22F7D747339FF89E2DD4DB49931A611E6EEDB79'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x3d82d
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x41451
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x41462
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x126778
        OriginalHex = (('00' * 132) -join '')
        PatchedHex = '536a006a004883ec20515b488b5108f00fba6a10087227488b01ff500831c931d24c8d05350000004989d9ff156ffc04004885c074104891ff1522fc040031c04883c4305bc3488b4308c64011005359488b01ff5010b805400080ebe3534883ec30515b6a0159ff154bfb04005359e830acf1ffff1546fb04005359488b01ff5010ebba'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c4c8
        OriginalHex = '1c20044001000000'
        PatchedHex = '7873124001000000'
      }
    )
  },
  # Desktop 26.917.8451.0 ships another re-sign of the same code: section headers and bodies
  # match D09A2F3F byte for byte; only the PE CheckSum and 5,371 certificate-overlay bytes differ.
  [ordered]@{
    Name = '@oai/sky 0.7.1 helper 2AA2A7A9 / Windows 10 screenshot backend'
    # Exact hashes and guarded regions are checked; Windows 10 capture acceptance is pending.
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.1'
    OriginalSha256 = '2AA2A7A93F5CF48399987CA0959DE5588293E6C7F04B68860812FA3D5412598C'
    PatchedSha256 = 'D958F97F3B0D694A8472E17DE64113831A72E8F6B7D031D405A45F39949B3999'
    Regions = @(
      [ordered]@{
        Name = 'optional-border-interface'
        Offset = 0x3d82d
        OriginalHex = '4889c64189d6eb4c'
        PatchedHex = 'e96f000000909090'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x41451
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x41462
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'mta-worker-wrapper'
        Offset = 0x126778
        OriginalHex = (('00' * 132) -join '')
        PatchedHex = '536a006a004883ec20515b488b5108f00fba6a10087227488b01ff500831c931d24c8d05350000004989d9ff156ffc04004885c074104891ff1522fc040031c04883c4305bc3488b4308c64011005359488b01ff5010b805400080ebe3534883ec30515b6a0159ff154bfb04005359e830acf1ffff1546fb04005359488b01ff5010ebba'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c4c8
        OriginalHex = '1c20044001000000'
        PatchedHex = '7873124001000000'
      }
    )
  },
  # 0.7.4 checks border-property availability, but the FrameArrived callback still
  # blocks on WinRT surface-copy completion on Windows 10. Its .text has no room
  # for the MTA wrapper and unwind data: map 512 bytes of the certificate overlay as a new RX
  # section and clear the invalidated embedded certificate directory. The complete
  # original is preserved for rollback; the outer MSIX is signed after patching.
  [ordered]@{
    Name = '@oai/sky 0.7.4 helper 219BFB75 / Windows 10 screenshot backend'
    # Native fixture captures pass; installed Desktop acceptance is recorded separately.
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.4'
    OriginalSha256 = '219BFB756D96BCE3EA6C0FFBEFB690C7FE3682E12117D330F46BC21BD1E2C576'
    PatchedSha256 = 'FFA903091DA4FA9A8ABC13C632ECBA6529D9908ABA6D3F28A4E369E61F8DA814'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = 'adac1700'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = '303d00000002020030823d1e06092a864886f70d010702a0823d0f30823d0b020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d06096086480165030402010500042088187e88d937407370a2a48baf58a85a6f860018fd5cc9f1bcc927eb0994ace0a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  # Same ten section headers and bodies as 219BFB75; only the checksum and
  # certificate bytes differ. Keep those original bytes specific to this hash.
  [ordered]@{
    Name = '@oai/sky 0.7.4 helper 8010E5ED / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.4'
    OriginalSha256 = '8010E5ED48DFD9C06B73B564E020ED1CCE5914071A46725C8702360E4C71DD9C'
    PatchedSha256 = '057170CDC8F87B005B66BF90AC9E14BB9CA644FAC7621110B1147138DB7C0D19'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = '4d321800'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = '303d00000002020030823d1e06092a864886f70d010702a0823d0f30823d0b020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d06096086480165030402010500042088187e88d937407370a2a48baf58a85a6f860018fd5cc9f1bcc927eb0994ace0a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  # Same ten section headers and bodies as 0.7.4-8010E5ED; timestamp, checksum and signing data differ.
  [ordered]@{
    Name = '@oai/sky 0.7.5 helper ABDD75DF / Windows 10 screenshot backend'
    ValidatedDesktopVersion = '26.928.1915.3'
    SkyVersion = '0.7.5'
    OriginalSha256 = 'ABDD75DF576B3CBCC7ED170DE1B4F27A65C81E25768A9B0B46D682FB586FB483'
    PatchedSha256 = '13C46D415AC4E69AA0E27F0B9DE3A18057ED16FFBC791E4D3B1DF65935DFFA65'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = '56131800'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = '303d00000002020030823d2106092a864886f70d010702a0823d1230823d0e020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d0609608648016503040201050004200d930646b99b447ecf79c733feebd4435a92ea4f76b517f6831f9c4d48f6b3b0a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  # Exact source bytes match ABDD75DF sections; Windows 10 live acceptance remains pending.
  [ordered]@{
    Name = '@oai/sky 0.7.5 helper 6EEAF314 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.5'
    OriginalSha256 = '6EEAF314A15936E549E47532E8DC62A01920BD38D65E7797E1C812E62199A741'
    PatchedSha256 = '2683A00FAFA247DCD1EDBD0DFF994360D09D2269DC7E8904AB83DE1F34051598'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = '9f801800'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = '303d00000002020030823d2106092a864886f70d010702a0823d1230823d0e020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d0609608648016503040201050004200d930646b99b447ecf79c733feebd4435a92ea4f76b517f6831f9c4d48f6b3b0a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.5 helper 25D792D0 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.5'
    OriginalSha256 = '25D792D0661D0E10D04D2CA3AABAE491FAE69F045CF27CF3AB9E906D7AD82910'
    PatchedSha256 = '28A3B973239DA2BAAAB220BC083FBBFFE960E5EC8BECF4B49F7B3E3DF625CA48'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = 'cf771800'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = '303d00000002020030823d2106092a864886f70d010702a0823d1230823d0e020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d0609608648016503040201050004200d930646b99b447ecf79c733feebd4435a92ea4f76b517f6831f9c4d48f6b3b0a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.6 helper F78948E6 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.6'
    OriginalSha256 = 'F78948E680EB005AEC483269AC19B7139C30685E07A2C18CB2AC5EF651B0F0FD'
    PatchedSha256 = '202FC10AF903D0CB8277EFB6EA36733F78BB5CB698F0C164A4536042629E8291'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = '41561800'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = '303d00000002020030823d1e06092a864886f70d010702a0823d0f30823d0b020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d0609608648016503040201050004204c00ba7938abe2b9f4f05194feb4a7c7cf654c684cc006326ac7d5b93fbd75efa0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.6 helper 63C98C4D / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.6'
    OriginalSha256 = '63C98C4DD5D707DF3240A04DA1FBF7FE47FF0622CF757EE886EEE96434D4E17A'
    PatchedSha256 = '5BAE07883BA804D9EB23BFBFFBC99FD83247896F6CFE66109A8F6C4C5EE13B94'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = '4cba1700'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700d0390000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = 'd039000000020200308239bf06092a864886f70d010702a08239b0308239ac020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d0609608648016503040201050004204c00ba7938abe2b9f4f05194feb4a7c7cf654c684cc006326ac7d5b93fbd75efa0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.6 helper 58FFF5E2 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.6'
    OriginalSha256 = '58FFF5E2359AA09528F48EF37651B9013B204F99E2FD381F0D3D980CF9D2E88D'
    PatchedSha256 = 'A7EF05E4DABAD5E9ED22709C3A7928A21D40689DB274276206EF25E87456670C'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = 'f2061800'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = '303d00000002020030823d2006092a864886f70d010702a0823d1130823d0d020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d0609608648016503040201050004202e73e380a0244388cf33d9bc22a4ca3d2f0437ace43600862a5e5aca1fb88979a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.12 helper AA6EB7E9 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.12'
    OriginalSha256 = 'AA6EB7E98D62888495F002168C3249D694912A81A029F32A1473F07E52B51679'
    PatchedSha256 = '02469CD31ABF82544A9EF21139C8302266CA4CAEF13D864D49C81C637D0AE326'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = 'c0051800'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = '303d00000002020030823d1e06092a864886f70d010702a0823d0f30823d0b020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d06096086480165030402010500042011d85de5e58471777dc5ab3a19148e103b6a22810cc3349533a6a8bd4bf2afa6a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.12 helper A8533C3D / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.12'
    OriginalSha256 = 'A8533C3D5F12114ABA5DB329AA2F591BDB66A8DE6C9741F436940158042D53AB'
    PatchedSha256 = '40B6ED3F0534EF1BF9D9F79ADF13365ECD75DF5DDE387D8A1F0287ED72338FE8'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = 'fd9d1800'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = '303d00000002020030823d1e06092a864886f70d010702a0823d0f30823d0b020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d06096086480165030402010500042011d85de5e58471777dc5ab3a19148e103b6a22810cc3349533a6a8bd4bf2afa6a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.12 helper 6FCC7C64 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.12'
    OriginalSha256 = '6FCC7C6482DFD9B8E0CFC07F55B89D526779948B9B3EDA30EB2495573A36CC08'
    PatchedSha256 = '7C4DC7060A6081506C1614EA0831523EF1D68201CF34E6BD7DE7FB787D63DFA2'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = '24da1700'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = '303d00000002020030823d1d06092a864886f70d010702a0823d0e30823d0a020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d06096086480165030402010500042011d85de5e58471777dc5ab3a19148e103b6a22810cc3349533a6a8bd4bf2afa6a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.13 helper 8A64A6A0 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.13'
    OriginalSha256 = '8A64A6A0FDEA2540F6D74D42EA826E928AD8F5C8891EEBE1CCCBBC8F6A70C2AE'
    PatchedSha256 = '8DCC49CB8CE2D341112681F7B96D09BF129F711A74C3C7AAD747D3403032CED0'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0a00'
        PatchedHex = '0b00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '00681200'
        PatchedHex = '006a1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00e01700'
        PatchedHex = '00f01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = 'c8da1700'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '006e1700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x318
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000e0170000020000006e170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176e00
        OriginalHex = '303d00000002020030823d2106092a864886f70d010702a0823d1230823d0e020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d060960864801650304020105000420af36768e13b742c21c1ae37b4ea067766b99b6c82ef4d61049717240cd1560e1a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15d88fffff4885c074114889c1ff158a8fffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff159d8effff4889d9e8ee43ecffff15978effff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418be
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418cf
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12c8c8
        OriginalHex = '8924044001000000'
        PatchedHex = '00e0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = 'd8840000'
        PatchedHex = 'f0840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x1574d8
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00e0170072e01700c0e0170080e01700b2e01700c8e01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.17 helper FC0447EF / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.17'
    OriginalSha256 = 'FC0447EFB1AA5A0C527AE88C2ADA9FF7DDC398501BF451275218F1F866424BA8'
    PatchedSha256 = 'C1B08268538E704ACFB4AFE6A8FE91D26B8D7DC9E0FD8D30E92A792964F6A151'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0900'
        PatchedHex = '0a00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '005a1200'
        PatchedHex = '005c1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00c01700'
        PatchedHex = '00d01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = '56ab1700'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '00641700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x2f0
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000c01700000200000064170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176400
        OriginalHex = '303d00000002020030823d1e06092a864886f70d010702a0823d0f30823d0b020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d06096086480165030402010500042084b36bc7c6365685dd0d511743df75e79c81e35cc7ab1767131e14127c52e86ba0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15f8a1ffff4885c074114889c1ff15aaa1ffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff15bda0ffff4889d9e8df63ecffff15b7a0ffff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418af
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418c0
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12bb00
        OriginalHex = '7a24044001000000'
        PatchedHex = '00c0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = '84840000'
        PatchedHex = '9c840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = '84840000'
        PatchedHex = '9c840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x156884
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00c0170072c01700c0c0170080c01700b2c01700c8c01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.17 helper 1F0DDEE3 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.17'
    OriginalSha256 = '1F0DDEE3E5955469D35A75A0E28CC491CCC5F46191F116547E671CA93F97331C'
    PatchedSha256 = '7EA9A40431C84E40A4AF51230C1C50588D9CE90019EB651D5A61563E7A10B59A'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0900'
        PatchedHex = '0a00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '005a1200'
        PatchedHex = '005c1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00c01700'
        PatchedHex = '00d01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = '68611800'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '00641700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x2f0
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000c01700000200000064170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176400
        OriginalHex = '303d00000002020030823d2106092a864886f70d010702a0823d1230823d0e020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d060960864801650304020105000420002f9c61886535f8863df82353d127bf6e23024beeb416d8e8f4e846894f936ea0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15f8a1ffff4885c074114889c1ff15aaa1ffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff15bda0ffff4889d9e8df63ecffff15b7a0ffff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418af
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418c0
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12bb00
        OriginalHex = '7a24044001000000'
        PatchedHex = '00c0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = '84840000'
        PatchedHex = '9c840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = '84840000'
        PatchedHex = '9c840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x156884
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00c0170072c01700c0c0170080c01700b2c01700c8c01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.17 helper 87ECB164 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.17'
    OriginalSha256 = '87ECB16498B8948590A134820FE9C9B3B6138197486BC82531BE29C5D3D5601A'
    PatchedSha256 = '225ABFB088EEFBBC3D8002CB85A60447479E4E40396250AFE10E648D9F4EC41A'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0900'
        PatchedHex = '0a00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '005a1200'
        PatchedHex = '005c1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00c01700'
        PatchedHex = '00d01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = '02331800'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '00641700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x2f0
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000c01700000200000064170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176400
        OriginalHex = '303d00000002020030823d2006092a864886f70d010702a0823d1130823d0d020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d060960864801650304020105000420df9136dca94fa53a5dca7ec8021d1bedc23611ed03090427b23104cdcc68b8dca0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15f8a1ffff4885c074114889c1ff15aaa1ffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff15bda0ffff4889d9e8df63ecffff15b7a0ffff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418af
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418c0
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12bb00
        OriginalHex = '7a24044001000000'
        PatchedHex = '00c0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = '84840000'
        PatchedHex = '9c840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = '84840000'
        PatchedHex = '9c840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x156884
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00c0170072c01700c0c0170080c01700b2c01700c8c01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.17 helper 7F73CF56 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.17'
    OriginalSha256 = '7F73CF564E1F7FF1CC6DFF117E2BAA6743BE2CB5423BDC0F50274FA0E9A4002C'
    PatchedSha256 = '36A28644DEAF935CEFFAD9C8CCFFB04317CDE7466A860304B703ACBF50086201'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0900'
        PatchedHex = '0a00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '005a1200'
        PatchedHex = '005c1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00c01700'
        PatchedHex = '00d01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = '32c81700'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '00641700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x2f0
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000c01700000200000064170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176400
        OriginalHex = '303d00000002020030823d1e06092a864886f70d010702a0823d0f30823d0b020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d060960864801650304020105000420fff4a64da8231a48e40a92732a14056c421c1e5b21a07e49eb1b832326b5e7e6a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15f8a1ffff4885c074114889c1ff15aaa1ffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff15bda0ffff4889d9e8df63ecffff15b7a0ffff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x418af
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x418c0
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12bb00
        OriginalHex = '7a24044001000000'
        PatchedHex = '00c0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = '84840000'
        PatchedHex = '9c840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = '84840000'
        PatchedHex = '9c840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x156884
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00c0170072c01700c0c0170080c01700b2c01700c8c01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.21 helper A1EB13F3 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.21'
    OriginalSha256 = 'A1EB13F38DC0214AE56D5C8B676B3740054A0818AB2BB68801B7AEDC85909DED'
    PatchedSha256 = '210502D9B2FD64F66613DDDD79BFA6942EB3CBC5472C10387AB72B9279406ADF'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0900'
        PatchedHex = '0a00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '005a1200'
        PatchedHex = '005c1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00c01700'
        PatchedHex = '00d01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = 'bcac1700'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '00661700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x2f0
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000c01700000200000066170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176600
        OriginalHex = '303d00000002020030823d2006092a864886f70d010702a0823d1130823d0d020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d06096086480165030402010500042070503aca72125a22b658f96ff5e834021d800962624f27845f018eec91a8190ea0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15f8a1ffff4885c074114889c1ff15aaa1ffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff15bda0ffff4889d9e8a964ecffff15b7a0ffff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x41979
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x4198a
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12bb48
        OriginalHex = '4425044001000000'
        PatchedHex = '00c0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = '78840000'
        PatchedHex = '90840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = '78840000'
        PatchedHex = '90840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x156a78
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00c0170072c01700c0c0170080c01700b2c01700c8c01700'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.21 helper 804E1248 / Windows 10 screenshot backend'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.21'
    OriginalSha256 = '804E124859CA964DE65DCE5DBAACCC984CBE04EEB4A211CF142E3083A5886692'
    PatchedSha256 = '0D89485AE06573C5F65DB35C6E3999C338F2F1B08BEABEA9F9EB429C448E41CD'
    Regions = @(
      [ordered]@{
        Name = 'pe-section-count'
        Offset = 0x86
        OriginalHex = '0900'
        PatchedHex = '0a00'
      },
      [ordered]@{
        Name = 'pe-size-of-code'
        Offset = 0x9c
        OriginalHex = '005a1200'
        PatchedHex = '005c1200'
      },
      [ordered]@{
        Name = 'pe-size-of-image'
        Offset = 0xd0
        OriginalHex = '00c01700'
        PatchedHex = '00d01700'
      },
      [ordered]@{
        Name = 'pe-checksum'
        Offset = 0xd8
        OriginalHex = 'a4861800'
        PatchedHex = '00000000'
      },
      [ordered]@{
        Name = 'pe-certificate-directory'
        Offset = 0x128
        OriginalHex = '00661700303d0000'
        PatchedHex = '0000000000000000'
      },
      [ordered]@{
        Name = 'mta-section-header'
        Offset = 0x2f0
        OriginalHex = '00000000000000000000000000000000000000000000000000000000000000000000000000000000'
        PatchedHex = '2e63757731300000d000000000c01700000200000066170000000000000000000000000020000060'
      },
      [ordered]@{
        Name = 'mta-wrapper-and-unwind'
        Offset = 0x176600
        OriginalHex = '303d00000002020030823d2106092a864886f70d010702a0823d1230823d0e020101310f300d06096086480165030402010500305c060a2b060104018237020104a04e304c3017060a2b06010401823702010f3009030100a004a20280003031300d0609608648016503040201050004208ad173d5e83eddc320fe640f68720c0cf14a7b1db2e0c7b4840319b84e626ad0a0822200308205cc308203b4a00302010202105498d2d1d45b1995481379c811c08799300d06092a864886f70d01010c05003077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f726974792032303230301e170d3230303431363138333631365a170d3435303431363138343434305a3077310b3009060355040613025553311e301c060355040a13154d6963726f736f667420436f72706f726174696f6e314830460603550403133f4d6963726f736f6674204964656e7469747920566572696669636174696f6e20526f6f7420436572746966696361746520417574686f72697479203230323030820222300d06092a864886f70d01010105000382020f003082020a0282020100b3912a07830667fd9e9d'
        PatchedHex = '534883ec304889cb488b5108f00fba6a1008723a488b01ff500831c931d24c8d055b0000004989d948c74424200000000048c744242800000000ff15f8a1ffff4885c074114889c1ff15aaa1ffff31c04883c4305bc3488b4308c64011004889d9488b01ff5010b8054000804883c4305bc3cccccccccccccccccccccccccccc534883ec204889cbb901000000ff15bda0ffff4889d9e8a964ecffff15b7a0ffff4889d9488b01ff501031c04883c4205bc3cccccccccccccccccccccccccccc0105020005520130010502000532013000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000'
      },
      [ordered]@{
        Name = 'frame-arrived-busy-return'
        Offset = 0x41979
        OriginalHex = '0f855b310000'
        PatchedHex = '0f853d310000'
      },
      [ordered]@{
        Name = 'frame-arrived-once-flag'
        Offset = 0x4198a
        OriginalHex = '740d'
        PatchedHex = 'eb0d'
      },
      [ordered]@{
        Name = 'frame-arrived-vtable'
        Offset = 0x12bb48
        OriginalHex = '4425044001000000'
        PatchedHex = '00c0174001000000'
      },
      [ordered]@{
        Name = 'pe-exception-directory-size'
        Offset = 0x124
        OriginalHex = '78840000'
        PatchedHex = '90840000'
      },
      [ordered]@{
        Name = 'pdata-virtual-size'
        Offset = 0x208
        OriginalHex = '78840000'
        PatchedHex = '90840000'
      },
      [ordered]@{
        Name = 'mta-runtime-functions'
        Offset = 0x156a78
        OriginalHex = '000000000000000000000000000000000000000000000000'
        PatchedHex = '00c0170072c01700c0c0170080c01700b2c01700c8c01700'
      }
    )
  }
)

$WindowCaptureProfiles = @(
  [ordered]@{
    Name = '@oai/sky 0.8.1 helper 430D2BDE / HWND capture overlay'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.8.1'
    OriginalSha256 = '430D2BDE630C996ED897166377A0C39C10EDF8A8FA0587FEE1A674B28AA3CB6F'
    PatchedSha256 = '2A3FDED00D316901F69AB71C10A2D3655596328DDC0A60CC57E7D1CA3919099F'
    Regions = @(
      [ordered]@{
        Name = 'window-cache-key'
        Offset = 0x3eca6
        OriginalHex = '48898c2408010000'
        PatchedHex = '4c89a42408010000'
      },
      [ordered]@{
        Name = 'window-crop-origin'
        Offset = 0x3ecdc
        OriginalHex = '2b7c24642b6c2468'
        PatchedHex = '31ff31ed90909090'
      },
      [ordered]@{
        Name = 'create-for-window'
        Offset = 0x3f15f
        OriginalHex = 'ff5020'
        PatchedHex = 'ff5018'
      },
      [ordered]@{
        Name = 'window-error-label'
        Offset = 0x140000
        OriginalHex = '494772617068696373436170747572654974656d496e7465726f702e437265617465466f724d6f6e69746f72206661696c6564'
        PatchedHex = '494772617068696373436170747572654974656d496e7465726f702e437265617465466f7257696e646f7720206661696c6564'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.8.0 helper 978003CC / HWND capture overlay'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.8.0'
    OriginalSha256 = '978003CC9EAB90CF23D90E646152406CBF681B09CC78E16164F9E97D5D1FB00A'
    PatchedSha256 = 'A6DE607E79BFCEA329FEDAC1E010B0B41646D969DE6187935E76C47878F05696'
    Regions = @(
      [ordered]@{
        Name = 'window-cache-key'
        Offset = 0x3e666
        OriginalHex = '48898c2408010000'
        PatchedHex = '4c89a42408010000'
      },
      [ordered]@{
        Name = 'window-crop-origin'
        Offset = 0x3e69c
        OriginalHex = '2b7c24742b6c2478'
        PatchedHex = '31ff31ed90909090'
      },
      [ordered]@{
        Name = 'create-for-window'
        Offset = 0x3eb22
        OriginalHex = 'ff5020'
        PatchedHex = 'ff5018'
      },
      [ordered]@{
        Name = 'window-error-label'
        Offset = 0x13c538
        OriginalHex = '494772617068696373436170747572654974656d496e7465726f702e437265617465466f724d6f6e69746f72206661696c6564'
        PatchedHex = '494772617068696373436170747572654974656d496e7465726f702e437265617465466f7257696e646f7720206661696c6564'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.8.0 helper D8CC8D34 / HWND capture overlay'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.8.0'
    OriginalSha256 = 'D8CC8D34C32FD9D84014ECE633A2F181F3118FD9B687CA9CA5791BA24085A27F'
    PatchedSha256 = '9192AA5FE33ED1A7CFAE98DD2E27746E413217D7B91116022A30A727C5B6211C'
    Regions = @(
      [ordered]@{
        Name = 'window-cache-key'
        Offset = 0x3e666
        OriginalHex = '48898c2408010000'
        PatchedHex = '4c89a42408010000'
      },
      [ordered]@{
        Name = 'window-crop-origin'
        Offset = 0x3e69c
        OriginalHex = '2b7c24742b6c2478'
        PatchedHex = '31ff31ed90909090'
      },
      [ordered]@{
        Name = 'create-for-window'
        Offset = 0x3eb22
        OriginalHex = 'ff5020'
        PatchedHex = 'ff5018'
      },
      [ordered]@{
        Name = 'window-error-label'
        Offset = 0x13c538
        OriginalHex = '494772617068696373436170747572654974656d496e7465726f702e437265617465466f724d6f6e69746f72206661696c6564'
        PatchedHex = '494772617068696373436170747572654974656d496e7465726f702e437265617465466f7257696e646f7720206661696c6564'
      }
    )
  },
  [ordered]@{
    Name = '@oai/sky 0.7.21 helper 0D89485A / HWND capture overlay'
    ValidatedDesktopVersion = $null
    SkyVersion = '0.7.21'
    OriginalSha256 = '0D89485AE06573C5F65DB35C6E3999C338F2F1B08BEABEA9F9EB429C448E41CD'
    PatchedSha256 = 'BAF8C5542B41B167EA04BA46C864C445F1365BBC096F1C9646748FCFF3E106E3'
    Regions = @(
      [ordered]@{
        Name = 'window-cache-key'
        Offset = 0x3cd4f
        OriginalHex = '48894c2440'
        PatchedHex = '4c89742440'
      },
      [ordered]@{
        Name = 'window-crop-origin'
        Offset = 0x3cdec
        OriginalHex = '2b7c2464442b642468'
        PatchedHex = '31ff4531e490909090'
      },
      [ordered]@{
        Name = 'create-for-window'
        Offset = 0x3d21e
        OriginalHex = 'ff5020'
        PatchedHex = 'ff5018'
      },
      [ordered]@{
        Name = 'window-error-label'
        Offset = 0x1387ef
        OriginalHex = '494772617068696373436170747572654974656d496e7465726f702e437265617465466f724d6f6e69746f72206661696c6564'
        PatchedHex = '494772617068696373436170747572654974656d496e7465726f702e437265617465466f7257696e646f7720206661696c6564'
      }
    )
  }
)

function Write-Log {
  param([string]$Message)
  Write-Host "$LogPrefix $Message"
}

function Convert-HexToBytes {
  param([string]$Hex)

  if ([string]::IsNullOrWhiteSpace($Hex) -or ($Hex.Length % 2) -ne 0 -or $Hex -notmatch '^[0-9A-Fa-f]+$') {
    throw 'invalid hexadecimal byte string'
  }

  $bytes = New-Object byte[] ($Hex.Length / 2)
  for ($index = 0; $index -lt $bytes.Length; $index += 1) {
    $bytes[$index] = [Convert]::ToByte($Hex.Substring($index * 2, 2), 16)
  }
  return $bytes
}

function Convert-BytesToHex {
  param([byte[]]$Bytes)
  return ([BitConverter]::ToString($Bytes) -replace '-', '').ToLowerInvariant()
}

function Get-Sha256FromBytes {
  param([byte[]]$Bytes)

  $sha256 = [System.Security.Cryptography.SHA256]::Create()
  try {
    return ([BitConverter]::ToString($sha256.ComputeHash($Bytes)) -replace '-', '')
  } finally {
    $sha256.Dispose()
  }
}

function Get-Sha256 {
  param([string]$Path)
  return Get-Sha256FromBytes ([IO.File]::ReadAllBytes($Path))
}

function Resolve-ActiveCuaBin {
  param($Paths, $Live)
  if ($Live.Backends.Count -eq 1) {
    if ($Live.Backends[0] -ieq $Paths.Cli) {
      if ($Live.NodeRepls.Count -eq 0 -or
          ($Live.NodeRepls.Count -eq 1 -and $Live.NodeRepls[0] -ieq $Paths.NodeRepl)) {
        return $Paths.Bin
      }
    } elseif ($Live.NodeRepls.Count -eq 1) {
      $root = Join-Path $env:LOCALAPPDATA 'OpenAI\Codex\runtimes\cua_node'
      $bin = Split-Path -Parent $Live.NodeRepls[0]
      if ((Split-Path -Leaf $bin) -ieq 'bin' -and
          (Split-Path -Parent (Split-Path -Parent $bin)) -ieq $root -and
          $Live.NodeRepls[0] -ieq (Join-Path $bin 'node_repl.exe')) {
        return $bin
      }
    }
  }
  throw 'Cannot identify one active Desktop runtime. Specify a verified -HelperPath.'
}

function Resolve-HelperPath {
  param([string]$RequestedPath)

  if (-not [string]::IsNullOrWhiteSpace($RequestedPath)) {
    if (-not (Test-Path -LiteralPath $RequestedPath -PathType Leaf)) {
      throw "Computer Use helper not found: $RequestedPath"
    }
    return [System.IO.Path]::GetFullPath($RequestedPath)
  }

  # Follow the current Desktop's app-server and its REPL, never the newest cache directory.
  . (Join-Path $PSScriptRoot 'lib\registered-desktop-runtime.ps1')
  $package = Get-RegisteredCodexDesktopPackage
  $paths = Get-RegisteredDesktopRuntimePaths $package
  $live = Get-RegisteredDesktopRuntimeEvidence $package
  $bin = Resolve-ActiveCuaBin -Paths $paths -Live $live
  $helper = Join-Path $bin 'node_modules\@oai\sky\bin\windows\codex-computer-use.exe'
  if (-not (Test-Path -LiteralPath $helper -PathType Leaf)) {
    throw 'Active Desktop helper is missing. Specify a verified -HelperPath.'
  }
  return $helper
}

function Get-SkyVersion {
  param([string]$ResolvedHelperPath)

  $skyRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $ResolvedHelperPath))
  $packagePath = Join-Path $skyRoot 'package.json'
  if (-not (Test-Path -LiteralPath $packagePath -PathType Leaf)) {
    return 'unknown'
  }

  return [string]((Get-Content -Raw -LiteralPath $packagePath | ConvertFrom-Json).version)
}

function Get-WindowsBuild {
  $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
  if ($os -and $os.BuildNumber) {
    return [int]$os.BuildNumber
  }
  return [Environment]::OSVersion.Version.Build
}

function Get-DesktopVersion {
  $package = Get-AppxPackage -Name OpenAI.Codex -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($package -and $package.Version) {
    return [string]$package.Version
  }
  return 'unknown-desktop'
}

function Get-BackupPath {
  param(
    [string]$SkyVersion,
    [string]$OriginalHash,
    [string]$DesktopVersion
  )

  $profileDirectory = "$DesktopVersion-sky-$SkyVersion-$($OriginalHash.Substring(0, 8))"
  return Join-Path (Join-Path $CodexHome 'backups\computer-use-helper') "$profileDirectory\codex-computer-use.exe.original"
}

function Resolve-OriginalBackupPath {
  param([string]$PreferredPath)

  if (Test-Path -LiteralPath $PreferredPath -PathType Leaf) {
    return $PreferredPath
  }

  $backupRoot = Join-Path $CodexHome 'backups\computer-use-helper'
  if (Test-Path -LiteralPath $backupRoot -PathType Container) {
    foreach ($candidate in @(Get-ChildItem -LiteralPath $backupRoot -Recurse -Filter 'codex-computer-use.exe.original' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)) {
      if ((Get-Sha256 $candidate.FullName) -eq $PatchProfile.OriginalSha256) {
        return $candidate.FullName
      }
    }
  }

  return $PreferredPath
}

function Assert-Regions {
  param(
    [byte[]]$FileBytes,
    [ValidateSet('Original', 'Patched')]
    [string]$State
  )

  foreach ($region in $PatchProfile.Regions) {
    $expectedHex = if ($State -eq 'Original') { $region.OriginalHex } else { $region.PatchedHex }
    $expected = Convert-HexToBytes $expectedHex
    if (($region.Offset + $expected.Length) -gt $FileBytes.Length) {
      throw "patch region is outside the helper: $($region.Name)"
    }

    $actual = New-Object byte[] $expected.Length
    [Array]::Copy($FileBytes, $region.Offset, $actual, 0, $actual.Length)
    if ((Convert-BytesToHex $actual) -ne $expectedHex.ToLowerInvariant()) {
      throw "helper bytes do not match the $State profile at $($region.Name) / 0x$('{0:X}' -f $region.Offset)"
    }
  }
}

function Set-PatchedRegions {
  param([byte[]]$FileBytes)

  foreach ($region in $PatchProfile.Regions) {
    $replacement = Convert-HexToBytes $region.PatchedHex
    [Array]::Copy($replacement, 0, $FileBytes, $region.Offset, $replacement.Length)
  }
}

function Stop-RunningHelper {
  param([string]$ResolvedHelperPath)

  $processes = @(Get-Process -Name 'codex-computer-use' -ErrorAction SilentlyContinue | Where-Object {
    $_.Path -and $_.Path.Equals($ResolvedHelperPath, [System.StringComparison]::OrdinalIgnoreCase)
  })

  if ($processes.Count -gt 0) {
    Write-Log "stopping helper processes: $($processes.Id -join ', ')"
    $processes | Stop-Process -Force
    foreach ($process in $processes) {
      if (-not $process.WaitForExit(5000)) {
        throw "helper process did not exit: $($process.Id)"
      }
    }
  }
}

if ($Install -and $Rollback) {
  throw 'choose either -Install or -Rollback'
}
if ($ComputeCandidateHash -and ($Install -or $Rollback)) {
  throw '-ComputeCandidateHash cannot be combined with -Install or -Rollback'
}

$resolvedHelperPath = Resolve-HelperPath $HelperPath
if (($Install -or $Rollback) -and $resolvedHelperPath -match '[\\/]WindowsApps[\\/]') {
  throw 'The packaged helper is read-only. Use a staged copy with -HelperPath.'
}
$skyVersion = Get-SkyVersion $resolvedHelperPath
$windowsBuild = Get-WindowsBuild
$desktopVersion = Get-DesktopVersion
$currentHash = Get-Sha256 $resolvedHelperPath
$windowProfile = $WindowCaptureProfiles | Where-Object {
  $currentHash -eq $_.PatchedSha256 -or ($WindowCapture -and $currentHash -eq $_.OriginalSha256)
} | Select-Object -First 1
# Keep the optional overlay recognizable during ordinary verification and repair.
$selectedProfiles = if ($WindowCapture -or $windowProfile) { $WindowCaptureProfiles } else { $PatchProfiles }
$PatchProfile = $selectedProfiles | Where-Object {
  $currentHash -eq $_.OriginalSha256 -or $currentHash -eq $_.PatchedSha256
} | Select-Object -First 1
$preferredBackupPath = if ($PatchProfile) {
  Get-BackupPath $skyVersion $PatchProfile.OriginalSha256 $desktopVersion
} else {
  $null
}
$state = if (-not $PatchProfile) {
  'unsupported'
} elseif ($currentHash -eq $PatchProfile.OriginalSha256) {
  'original-patchable'
} elseif ($currentHash -eq $PatchProfile.PatchedSha256) {
  'patched'
} else {
  'unsupported'
}
$backupPath = if (-not $PatchProfile) {
  $null
} elseif ($state -eq 'patched') {
  Resolve-OriginalBackupPath $preferredBackupPath
} else {
  $preferredBackupPath
}

if ($ComputeCandidateHash) {
  if ($state -ne 'original-patchable') {
    throw "candidate hash requires an exact supported original helper; state=$state"
  }
  if ($skyVersion -ne $PatchProfile.SkyVersion) {
    throw "this profile requires @oai/sky $($PatchProfile.SkyVersion); detected $skyVersion"
  }

  $candidateBytes = [IO.File]::ReadAllBytes($resolvedHelperPath)
  Assert-Regions $candidateBytes 'Original'
  Set-PatchedRegions $candidateBytes
  $candidateHash = Get-Sha256FromBytes $candidateBytes
  if ($candidateHash -ne $PatchProfile.PatchedSha256) {
    throw "patched helper candidate hash mismatch: $candidateHash"
  }
  $candidateHash
  return
}

if (-not $Install -and -not $Rollback) {
  [pscustomobject]@{
    Profile = if ($PatchProfile) { $PatchProfile.Name } else { 'unrecognized helper' }
    HelperPath = $resolvedHelperPath
    CurrentDesktopVersion = $desktopVersion
    EndToEndValidatedDesktopVersion = if ($PatchProfile) { $PatchProfile.ValidatedDesktopVersion } else { $null }
    SkyVersion = $skyVersion
    WindowsBuild = $windowsBuild
    State = $state
    Sha256 = $currentHash
    BackupPath = $backupPath
  }
  return
}

if ($Install) {
  if ($state -eq 'patched') {
    Assert-Regions ([IO.File]::ReadAllBytes($resolvedHelperPath)) 'Patched'
    Write-Log "already patched: $resolvedHelperPath"
    return
  }
  if ($state -ne 'original-patchable') {
    throw "unsupported helper SHA-256: $currentHash"
  }
  if ($WindowCapture -and $PatchProfile.SkyVersion -in @('0.8.0','0.8.1') -and
      [string]::IsNullOrWhiteSpace($HelperPath)) {
    throw 'Experimental HWND capture requires an explicitly verified -HelperPath.'
  }
  if ($windowsBuild -ge 22000) {
    throw "this profile is limited to Windows 10; detected build $windowsBuild"
  }
  if ($skyVersion -ne $PatchProfile.SkyVersion) {
    throw "this profile requires @oai/sky $($PatchProfile.SkyVersion); detected $skyVersion"
  }

  $bytes = [IO.File]::ReadAllBytes($resolvedHelperPath)
  Assert-Regions $bytes 'Original'
  Set-PatchedRegions $bytes

  $tempPath = "$resolvedHelperPath.win10-screenshot-$([guid]::NewGuid().ToString('N')).tmp"
  try {
    [IO.File]::WriteAllBytes($tempPath, $bytes)
    $tempHash = Get-Sha256 $tempPath
    if ($tempHash -ne $PatchProfile.PatchedSha256) {
      throw "patched helper hash mismatch: $tempHash"
    }

    if (-not $PSCmdlet.ShouldProcess($resolvedHelperPath, 'Install the hash-guarded Windows 10 screenshot backend patch')) {
      return
    }

    if (Test-Path -LiteralPath $backupPath -PathType Leaf) {
      $backupHash = Get-Sha256 $backupPath
      if ($backupHash -ne $PatchProfile.OriginalSha256) {
        throw "existing helper backup has an unexpected SHA-256: $backupPath / $backupHash"
      }
    } else {
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $backupPath) | Out-Null
      Copy-Item -LiteralPath $resolvedHelperPath -Destination $backupPath -Force
      if ((Get-Sha256 $backupPath) -ne $PatchProfile.OriginalSha256) {
        throw "helper backup verification failed: $backupPath"
      }
      Write-Log "original helper backup: $backupPath"
    }

    Stop-RunningHelper $resolvedHelperPath
    Copy-Item -LiteralPath $tempPath -Destination $resolvedHelperPath -Force
    if ((Get-Sha256 $resolvedHelperPath) -ne $PatchProfile.PatchedSha256) {
      throw "installed helper verification failed: $resolvedHelperPath"
    }
    Write-Log "installed and verified: $resolvedHelperPath"
  } finally {
    Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue -WhatIf:$false
  }
  return
}

if ($state -eq 'original-patchable') {
  Write-Log "already rolled back: $resolvedHelperPath"
  return
}
if ($state -ne 'patched') {
  throw "cannot roll back unsupported helper SHA-256: $currentHash"
}
if (-not (Test-Path -LiteralPath $backupPath -PathType Leaf)) {
  throw "original helper backup not found: $backupPath"
}
if ((Get-Sha256 $backupPath) -ne $PatchProfile.OriginalSha256) {
  throw "original helper backup hash mismatch: $backupPath"
}

if ($PSCmdlet.ShouldProcess($resolvedHelperPath, 'Restore the original Computer Use helper')) {
  Stop-RunningHelper $resolvedHelperPath
  Copy-Item -LiteralPath $backupPath -Destination $resolvedHelperPath -Force
  if ((Get-Sha256 $resolvedHelperPath) -ne $PatchProfile.OriginalSha256) {
    throw "rollback verification failed: $resolvedHelperPath"
  }
  Write-Log "rolled back and verified: $resolvedHelperPath"
}
