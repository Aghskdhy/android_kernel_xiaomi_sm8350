/*
 * Copyright (c) 2018, The Linux Foundation. All rights reserved.
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License version 2 and
 * only version 2 as published by the Free Software Foundation.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 */

#define pr_fmt(fmt) "clk: %s: " fmt, __func__

#include <linux/kernel.h>
#include <linux/err.h>
#include <linux/platform_device.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/of_device.h>
#include <linux/clk.h>
#include <linux/clk-provider.h>
#include <linux/regmap.h>
#include <linux/mfd/syscon.h>

#include "clk-debug.h"
#include "common.h"

static struct measure_clk_data debug_mux_priv = {
	.ctl_reg = 0x62024,
	.status_reg = 0x62028,
	.xo_div4_cbcr = 0x43008,
};

/* CAM CC local debug mux. */
static const char *const cam_cc_debug_mux_parent_names[] = {
	"cam_cc_bps_ahb_clk", "cam_cc_bps_areg_clk",
	"cam_cc_bps_axi_clk", "cam_cc_bps_clk",
	"cam_cc_camnoc_axi_clk", "cam_cc_camnoc_dcd_xo_clk",
	"cam_cc_cci_0_clk", "cam_cc_cci_1_clk",
	"cam_cc_core_ahb_clk", "cam_cc_cpas_ahb_clk",
	"cam_cc_csi0phytimer_clk", "cam_cc_csi1phytimer_clk",
	"cam_cc_csi2phytimer_clk", "cam_cc_csi3phytimer_clk",
	"cam_cc_csiphy0_clk", "cam_cc_csiphy1_clk",
	"cam_cc_csiphy2_clk", "cam_cc_csiphy3_clk",
	"cam_cc_fd_core_clk", "cam_cc_fd_core_uar_clk",
	"cam_cc_gdsc_clk", "cam_cc_icp_ahb_clk",
	"cam_cc_icp_clk", "cam_cc_ife_0_axi_clk",
	"cam_cc_ife_0_clk", "cam_cc_ife_0_cphy_rx_clk",
	"cam_cc_ife_0_csid_clk", "cam_cc_ife_0_dsp_clk",
	"cam_cc_ife_1_axi_clk", "cam_cc_ife_1_clk",
	"cam_cc_ife_1_cphy_rx_clk", "cam_cc_ife_1_csid_clk",
	"cam_cc_ife_1_dsp_clk", "cam_cc_ife_lite_clk",
	"cam_cc_ife_lite_cphy_rx_clk", "cam_cc_ife_lite_csid_clk",
	"cam_cc_ipe_0_ahb_clk", "cam_cc_ipe_0_areg_clk",
	"cam_cc_ipe_0_axi_clk", "cam_cc_ipe_0_clk",
	"cam_cc_ipe_1_ahb_clk", "cam_cc_ipe_1_areg_clk",
	"cam_cc_ipe_1_axi_clk", "cam_cc_ipe_1_clk",
	"cam_cc_jpeg_clk", "cam_cc_lrme_clk",
	"cam_cc_mclk0_clk", "cam_cc_mclk1_clk",
	"cam_cc_mclk2_clk", "cam_cc_mclk3_clk",
	"cam_cc_sleep_clk"
};

static int cam_cc_debug_mux_sels[] = {
	0xE, 0xD, 0xC, 0xB, 0x27, 0x33, 0x2A, 0x3B,
	0x2E, 0x2C, 0x5, 0x7, 0x9, 0x35, 0x6, 0x8,
	0xA, 0x36, 0x28, 0x29, 0x3C, 0x37, 0x26, 0x1B,
	0x17, 0x1A, 0x19, 0x18, 0x21, 0x1D, 0x20, 0x1F,
	0x1E, 0x22, 0x24, 0x23, 0x12, 0x11, 0x10, 0xF,
	0x16, 0x15, 0x14, 0x13, 0x25, 0x2B, 0x1, 0x2,
	0x3, 0x4, 0x3F
};

static struct clk_debug_mux cam_cc_debug_mux = {
	.priv = &debug_mux_priv,
	.debug_offset = 0xD000,
	.post_div_offset = 0xD004,
	.cbcr_offset = 0xD008,
	.src_sel_mask = 0xFF,
	.src_sel_shift = 0,
	.post_div_mask = 0xF,
	.post_div_shift = 0,
	.post_div_val = 4,
	.mux_sels = cam_cc_debug_mux_sels,
	.hw.init = &(struct clk_init_data){
		.name = "cam_cc_debug_mux",
		.ops = &clk_debug_mux_ops,
		.parent_names = cam_cc_debug_mux_parent_names,
		.num_parents = ARRAY_SIZE(cam_cc_debug_mux_parent_names),
		.flags = CLK_IS_MEASURE,
	},
};

/* DISP CC local debug mux. */
static const char *const disp_cc_debug_mux_parent_names[] = {
	"disp_cc_mdss_ahb_clk", "disp_cc_mdss_byte0_clk",
	"disp_cc_mdss_byte0_intf_clk", "disp_cc_mdss_byte1_clk",
	"disp_cc_mdss_byte1_intf_clk", "disp_cc_mdss_dp_aux_clk",
	"disp_cc_mdss_dp_crypto_clk", "disp_cc_mdss_dp_link_clk",
	"disp_cc_mdss_dp_link_intf_clk", "disp_cc_mdss_dp_pixel1_clk",
	"disp_cc_mdss_dp_pixel_clk", "disp_cc_mdss_esc0_clk",
	"disp_cc_mdss_esc1_clk", "disp_cc_mdss_mdp_clk",
	"disp_cc_mdss_mdp_lut_clk", "disp_cc_mdss_non_gdsc_ahb_clk",
	"disp_cc_mdss_pclk0_clk", "disp_cc_mdss_pclk1_clk",
	"disp_cc_mdss_rot_clk", "disp_cc_mdss_rscc_ahb_clk",
	"disp_cc_mdss_rscc_vsync_clk", "disp_cc_mdss_vsync_clk",
	"disp_cc_xo_clk"
};

static int disp_cc_debug_mux_sels[] = {
	0x1F, 0x13, 0x14, 0x15, 0x16, 0x1E, 0x1B, 0x19,
	0x1A, 0x1D, 0x1C, 0x17, 0x18, 0xF, 0x11, 0x20,
	0xD, 0xE, 0x10, 0x22, 0x21, 0x12, 0x2A
};

static struct clk_debug_mux disp_cc_debug_mux = {
	.priv = &debug_mux_priv,
	.debug_offset = 0x7000,
	.post_div_offset = 0x5008,
	.cbcr_offset = 0x500C,
	.src_sel_mask = 0xFF,
	.src_sel_shift = 0,
	.post_div_mask = 0x3,
	.post_div_shift = 0,
	.post_div_val = 4,
	.mux_sels = disp_cc_debug_mux_sels,
	.hw.init = &(struct clk_init_data){
		.name = "disp_cc_debug_mux",
		.ops = &clk_debug_mux_ops,
		.parent_names = disp_cc_debug_mux_parent_names,
		.num_parents = ARRAY_SIZE(disp_cc_debug_mux_parent_names),
		.flags = CLK_IS_MEASURE,
	},
};

/* GPU CC local debug mux. */
static const char *const gpu_cc_debug_mux_parent_names[] = {
	"gpu_cc_acd_ahb_clk", "gpu_cc_acd_cxo_clk",
	"gpu_cc_ahb_clk", "gpu_cc_crc_ahb_clk",
	"gpu_cc_cx_apb_clk", "gpu_cc_cx_gfx3d_clk",
	"gpu_cc_cx_gfx3d_slv_clk", "gpu_cc_cx_gmu_clk",
	"gpu_cc_cx_snoc_dvm_clk", "gpu_cc_cxo_aon_clk",
	"gpu_cc_cxo_clk", "gpu_cc_gx_cxo_clk",
	"gpu_cc_gx_gfx3d_clk", "gpu_cc_gx_gmu_clk",
	"gpu_cc_gx_vsense_clk"
};

static int gpu_cc_debug_mux_sels[] = {
	0x20, 0x1F, 0x11, 0x12, 0x15, 0x1A, 0x1B, 0x19,
	0x16, 0xB, 0xA, 0xF, 0xC, 0x10, 0xD
};

static struct clk_debug_mux gpu_cc_debug_mux = {
	.priv = &debug_mux_priv,
	.debug_offset = 0x1568,
	.post_div_offset = 0x10FC,
	.cbcr_offset = 0x1100,
	.src_sel_mask = 0xFF,
	.src_sel_shift = 0,
	.post_div_mask = 0x3,
	.post_div_shift = 0,
	.post_div_val = 2,
	.mux_sels = gpu_cc_debug_mux_sels,
	.hw.init = &(struct clk_init_data){
		.name = "gpu_cc_debug_mux",
		.ops = &clk_debug_mux_ops,
		.parent_names = gpu_cc_debug_mux_parent_names,
		.num_parents = ARRAY_SIZE(gpu_cc_debug_mux_parent_names),
		.flags = CLK_IS_MEASURE,
	},
};

/* NPU CC local debug mux. */
static const char *const npu_cc_debug_mux_parent_names[] = {
	"npu_cc_armwic_core_clk", "npu_cc_bto_core_clk",
	"npu_cc_bwmon_clk", "npu_cc_cal_dp_cdc_clk",
	"npu_cc_cal_dp_clk", "npu_cc_comp_noc_axi_clk",
	"npu_cc_conf_noc_ahb_clk", "npu_cc_npu_core_apb_clk",
	"npu_cc_npu_core_atb_clk", "npu_cc_npu_core_clk",
	"npu_cc_npu_core_cti_clk", "npu_cc_npu_cpc_clk",
	"npu_cc_npu_cpc_timer_clk", "npu_cc_perf_cnt_clk",
	"npu_cc_qtimer_core_clk", "npu_cc_sleep_clk",
	"npu_cc_xo_clk"
};

static int npu_cc_debug_mux_sels[] = {
	0x4, 0x12, 0xF, 0x8, 0x1, 0x9, 0xA, 0xE,
	0xB, 0x2, 0xC, 0x3, 0x5, 0x10, 0x6, 0x7,
	0x11
};

static struct clk_debug_mux npu_cc_debug_mux = {
	.priv = &debug_mux_priv,
	.debug_offset = 0x4000,
	.post_div_offset = 0x3004,
	.cbcr_offset = 0x3008,
	.src_sel_mask = 0xFF,
	.src_sel_shift = 0,
	.post_div_mask = 0x3,
	.post_div_shift = 0,
	.post_div_val = 2,
	.mux_sels = npu_cc_debug_mux_sels,
	.hw.init = &(struct clk_init_data){
		.name = "npu_cc_debug_mux",
		.ops = &clk_debug_mux_ops,
		.parent_names = npu_cc_debug_mux_parent_names,
		.num_parents = ARRAY_SIZE(npu_cc_debug_mux_parent_names),
		.flags = CLK_IS_MEASURE,
	},
};

/* VIDEO CC local debug mux. */
static const char *const video_cc_debug_mux_parent_names[] = {
	"video_cc_apb_clk", "video_cc_at_clk",
	"video_cc_iris_ahb_clk", "video_cc_mvs0_axi_clk",
	"video_cc_mvs0_core_clk", "video_cc_mvs1_axi_clk",
	"video_cc_mvs1_core_clk", "video_cc_mvsc_core_clk",
	"video_cc_mvsc_ctl_axi_clk", "video_cc_venus_ahb_clk",
	"video_cc_xo_clk"
};

static int video_cc_debug_mux_sels[] = {
	0xE, 0x11, 0x7, 0xB, 0x3, 0xC, 0x5, 0x1,
	0xA, 0xF, 0x8
};

static struct clk_debug_mux video_cc_debug_mux = {
	.priv = &debug_mux_priv,
	.debug_offset = 0xACC,
	.post_div_offset = 0x938,
	.cbcr_offset = 0x940,
	.src_sel_mask = 0x3F,
	.src_sel_shift = 0,
	.post_div_mask = 0x7,
	.post_div_shift = 0,
	.post_div_val = 5,
	.mux_sels = video_cc_debug_mux_sels,
	.hw.init = &(struct clk_init_data){
		.name = "video_cc_debug_mux",
		.ops = &clk_debug_mux_ops,
		.parent_names = video_cc_debug_mux_parent_names,
		.num_parents = ARRAY_SIZE(video_cc_debug_mux_parent_names),
		.flags = CLK_IS_MEASURE,
	},
};

/* CPU CC local debug mux. */
static const char *const cpu_cc_debug_mux_parent_names[] = {
	"l3_clk", "pwrcl_clk",
	"perfcl_clk"
};

static int cpu_cc_debug_mux_sels[] = {
	0x46, 0x44, 0x45
};

static int cpu_cc_debug_mux_pre_div_vals[] = { 16, 16, 16 };

static struct clk_debug_mux cpu_cc_debug_mux = {
	.priv = &debug_mux_priv,
	.debug_offset = 0x0,
	.post_div_offset = 0x0,
	.cbcr_offset = U32_MAX,
	.src_sel_mask = 0x7F,
	.src_sel_shift = 4,
	.post_div_mask = 0xf,
	.post_div_shift = 11,
	.post_div_val = 1,
	.mux_sels = cpu_cc_debug_mux_sels,
	.pre_div_vals = cpu_cc_debug_mux_pre_div_vals,
	.hw.init = &(struct clk_init_data){
		.name = "cpu_cc_debug_mux",
		.ops = &clk_debug_mux_ops,
		.parent_names = cpu_cc_debug_mux_parent_names,
		.num_parents = ARRAY_SIZE(cpu_cc_debug_mux_parent_names),
		.flags = CLK_IS_MEASURE,
	},
};

/* MCCC exposes its clock rate through the period register. */
static const char *const mc_cc_debug_mux_parent_names[] = {
	"measure_only_mccc_clk",
};

static struct clk_debug_mux mc_cc_debug_mux = {
	.priv = &debug_mux_priv,
	.period_offset = 0x50,
	.hw.init = &(struct clk_init_data){
		.name = "mc_cc_debug_mux",
		.ops = &clk_debug_mux_ops,
		.parent_names = mc_cc_debug_mux_parent_names,
		.num_parents = ARRAY_SIZE(mc_cc_debug_mux_parent_names),
		.flags = CLK_IS_MEASURE,
	},
};

/* Primary GCC mux parents: secondary CC muxes and GCC clocks. */
static const char *const gcc_debug_mux_parent_names[] = {
	"cam_cc_debug_mux", "disp_cc_debug_mux",
	"gcc_aggre_noc_pcie_tbu_clk", "gcc_aggre_ufs_phy_axi_clk",
	"gcc_aggre_usb3_prim_axi_clk", "gcc_apc_vs_clk",
	"gcc_boot_rom_ahb_clk", "gcc_camera_ahb_clk",
	"gcc_camera_hf_axi_clk", "gcc_camera_sf_axi_clk",
	"gcc_camera_xo_clk", "gcc_ce1_ahb_clk",
	"gcc_ce1_axi_clk", "gcc_ce1_clk",
	"gcc_cfg_noc_usb3_prim_axi_clk", "gcc_cpuss_ahb_clk",
	"gcc_cpuss_gnoc_clk", "gcc_cpuss_rbcpr_clk",
	"gcc_ddrss_gpu_axi_clk", "gcc_disp_ahb_clk",
	"gcc_disp_gpll0_clk_src", "gcc_disp_gpll0_div_clk_src",
	"gcc_disp_hf_axi_clk", "gcc_disp_sf_axi_clk",
	"gcc_disp_xo_clk", "gcc_gp1_clk",
	"gcc_gp2_clk", "gcc_gp3_clk",
	"gcc_gpu_cfg_ahb_clk", "gcc_gpu_gpll0_clk_src",
	"gcc_gpu_gpll0_div_clk_src", "gcc_gpu_memnoc_gfx_clk",
	"gcc_gpu_snoc_dvm_gfx_clk", "gcc_gpu_vs_clk",
	"gcc_npu_axi_clk", "gcc_npu_cfg_ahb_clk",
	"gcc_npu_gpll0_clk_src", "gcc_npu_gpll0_div_clk_src",
	"gcc_pcie_0_aux_clk", "gcc_pcie_0_cfg_ahb_clk",
	"gcc_pcie_0_mstr_axi_clk", "gcc_pcie_0_pipe_clk",
	"gcc_pcie_0_slv_axi_clk", "gcc_pcie_0_slv_q2a_axi_clk",
	"gcc_pcie_phy_aux_clk", "gcc_pcie_phy_refgen_clk",
	"gcc_pdm2_clk", "gcc_pdm_ahb_clk",
	"gcc_pdm_xo4_clk", "gcc_prng_ahb_clk",
	"gcc_qupv3_wrap0_core_2x_clk", "gcc_qupv3_wrap0_core_clk",
	"gcc_qupv3_wrap0_s0_clk", "gcc_qupv3_wrap0_s1_clk",
	"gcc_qupv3_wrap0_s2_clk", "gcc_qupv3_wrap0_s3_clk",
	"gcc_qupv3_wrap0_s4_clk", "gcc_qupv3_wrap0_s5_clk",
	"gcc_qupv3_wrap0_s6_clk", "gcc_qupv3_wrap0_s7_clk",
	"gcc_qupv3_wrap1_core_2x_clk", "gcc_qupv3_wrap1_core_clk",
	"gcc_qupv3_wrap1_s0_clk", "gcc_qupv3_wrap1_s1_clk",
	"gcc_qupv3_wrap1_s2_clk", "gcc_qupv3_wrap1_s3_clk",
	"gcc_qupv3_wrap1_s4_clk", "gcc_qupv3_wrap1_s5_clk",
	"gcc_qupv3_wrap1_s6_clk", "gcc_qupv3_wrap1_s7_clk",
	"gcc_qupv3_wrap_0_m_ahb_clk", "gcc_qupv3_wrap_0_s_ahb_clk",
	"gcc_qupv3_wrap_1_m_ahb_clk", "gcc_qupv3_wrap_1_s_ahb_clk",
	"gcc_sdcc1_ahb_clk", "gcc_sdcc1_apps_clk",
	"gcc_sdcc1_ice_core_clk", "gcc_sdcc2_ahb_clk",
	"gcc_sdcc2_apps_clk", "gcc_sdcc4_ahb_clk",
	"gcc_sdcc4_apps_clk", "gcc_sys_noc_cpuss_ahb_clk",
	"gcc_tsif_ahb_clk", "gcc_tsif_inactivity_timers_clk",
	"gcc_tsif_ref_clk", "gcc_ufs_phy_ahb_clk",
	"gcc_ufs_phy_axi_clk", "gcc_ufs_phy_ice_core_clk",
	"gcc_ufs_phy_phy_aux_clk", "gcc_ufs_phy_rx_symbol_0_clk",
	"gcc_ufs_phy_tx_symbol_0_clk", "gcc_ufs_phy_unipro_core_clk",
	"gcc_usb30_prim_master_clk", "gcc_usb30_prim_mock_utmi_clk",
	"gcc_usb30_prim_sleep_clk", "gcc_usb3_prim_phy_aux_clk",
	"gcc_usb3_prim_phy_com_aux_clk", "gcc_usb3_prim_phy_pipe_clk",
	"gcc_usb_phy_cfg_ahb2phy_clk", "gcc_vdda_vs_clk",
	"gcc_vddcx_vs_clk", "gcc_vddmx_vs_clk",
	"gcc_video_ahb_clk", "gcc_video_axi_clk",
	"gcc_video_xo_clk", "gcc_vs_ctrl_ahb_clk",
	"gcc_vs_ctrl_clk", "mc_cc_debug_mux",
	"measure_only_cnoc_clk", "measure_only_ipa_2x_clk",
	"measure_only_snoc_clk", "gpu_cc_debug_mux",
	"npu_cc_debug_mux", "video_cc_debug_mux",
	"cpu_cc_debug_mux"
};

static int gcc_debug_mux_sels[] = {
	0x46, 0x47, 0x2D, 0x11D, 0x11B, 0x113, 0x94, 0x3A,
	0x40, 0x176, 0x43, 0xA9, 0xA8, 0xA7, 0x1D, 0xCE,
	0xCF, 0xD0, 0xBB, 0x3B, 0x4C, 0x4D, 0x41, 0x177,
	0x44, 0xDE, 0xDF, 0xE0, 0x142, 0x148, 0x149, 0x145,
	0x147, 0x112, 0x16A, 0x169, 0x16D, 0x16E, 0xE5, 0xE4,
	0xE3, 0xE6, 0xE2, 0xE1, 0xEF, 0x160, 0x8E, 0x8C,
	0x8D, 0x8F, 0x77, 0x76, 0x78, 0x79, 0x7A, 0x7B,
	0x7C, 0x7D, 0x7E, 0x7F, 0x80, 0x81, 0x84, 0x85,
	0x86, 0x87, 0x88, 0x89, 0x8A, 0x8B, 0x74, 0x75,
	0x82, 0x83, 0x15C, 0x15B, 0x15D, 0x71, 0x70, 0x73,
	0x72, 0xC, 0x90, 0x92, 0x91, 0xFC, 0xFB, 0x102,
	0x103, 0xFE, 0xFD, 0x101, 0x5F, 0x61, 0x60, 0x62,
	0x63, 0x64, 0x6F, 0x10E, 0x10C, 0x10D, 0x39, 0x3F,
	0x42, 0x110, 0x10F, 0xC2, 0x15, 0x128, 0x7, 0x144,
	0x16F, 0x48, 0xD6
};

/* Primary mux post-divider is programmed per selected source. */
static u32 gcc_debug_mux_post_div_vals[] = {
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 4, 4, 4, 4, 4,
	4, 4, 4, 1, 1, 1, 1, 4,
	4, 4, 4
};

static struct clk_debug_mux gcc_debug_mux = {
	.priv = &debug_mux_priv,
	.debug_offset = 0x62008,
	.post_div_offset = 0x62000,
	.cbcr_offset = 0x62004,
	.src_sel_mask = 0x3FF,
	.src_sel_shift = 0,
	.post_div_mask = 0xF,
	.post_div_shift = 0,
	.post_div_val = 1,
	.post_div_vals = gcc_debug_mux_post_div_vals,
	.mux_sels = gcc_debug_mux_sels,
	.hw.init = &(struct clk_init_data){
		.name = "gcc_debug_mux",
		.ops = &clk_debug_mux_ops,
		.parent_names = gcc_debug_mux_parent_names,
		.num_parents = ARRAY_SIZE(gcc_debug_mux_parent_names),
		.flags = CLK_IS_MEASURE,
	},
};

static struct mux_regmap_names mux_list[] = {
	{ .mux = &cam_cc_debug_mux, .regmap_name = "qcom,camcc" },
	{ .mux = &disp_cc_debug_mux, .regmap_name = "qcom,dispcc" },
	{ .mux = &gpu_cc_debug_mux, .regmap_name = "qcom,gpucc" },
	{ .mux = &npu_cc_debug_mux, .regmap_name = "qcom,npucc" },
	{ .mux = &video_cc_debug_mux, .regmap_name = "qcom,videocc" },
	{ .mux = &cpu_cc_debug_mux, .regmap_name = "qcom,cpucc" },
	{ .mux = &mc_cc_debug_mux, .regmap_name = "qcom,mccc" },
	{ .mux = &gcc_debug_mux, .regmap_name = "qcom,gcc" },
};

static struct clk_dummy measure_only_cnoc_clk = {
	.rrate = 1000,
	.hw.init = &(struct clk_init_data){
		.name = "measure_only_cnoc_clk",
		.ops = &clk_dummy_ops,
	},
};

static struct clk_dummy measure_only_ipa_2x_clk = {
	.rrate = 1000,
	.hw.init = &(struct clk_init_data){
		.name = "measure_only_ipa_2x_clk",
		.ops = &clk_dummy_ops,
	},
};

static struct clk_dummy measure_only_mccc_clk = {
	.rrate = 1000,
	.hw.init = &(struct clk_init_data){
		.name = "measure_only_mccc_clk",
		.ops = &clk_dummy_ops,
	},
};

static struct clk_dummy measure_only_snoc_clk = {
	.rrate = 1000,
	.hw.init = &(struct clk_init_data){
		.name = "measure_only_snoc_clk",
		.ops = &clk_dummy_ops,
	},
};

static struct clk_hw *debugcc_sdmmagpie_hws[] = {
	&measure_only_cnoc_clk.hw,
	&measure_only_ipa_2x_clk.hw,
	&measure_only_mccc_clk.hw,
	&measure_only_snoc_clk.hw,
};

static const struct of_device_id clk_debug_match_table[] = {
	{ .compatible = "qcom,debugcc-sdmmagpie" },
	{ }
};
MODULE_DEVICE_TABLE(of, clk_debug_match_table);

static int clk_debug_sdmmagpie_probe(struct platform_device *pdev)
{
	struct clk *clk;
	int ret, i;

	BUILD_BUG_ON(ARRAY_SIZE(gcc_debug_mux_parent_names) !=
		     ARRAY_SIZE(gcc_debug_mux_sels));
	BUILD_BUG_ON(ARRAY_SIZE(gcc_debug_mux_parent_names) !=
		     ARRAY_SIZE(gcc_debug_mux_post_div_vals));
	BUILD_BUG_ON(ARRAY_SIZE(cam_cc_debug_mux_parent_names) !=
		     ARRAY_SIZE(cam_cc_debug_mux_sels));
	BUILD_BUG_ON(ARRAY_SIZE(disp_cc_debug_mux_parent_names) !=
		     ARRAY_SIZE(disp_cc_debug_mux_sels));
	BUILD_BUG_ON(ARRAY_SIZE(gpu_cc_debug_mux_parent_names) !=
		     ARRAY_SIZE(gpu_cc_debug_mux_sels));
	BUILD_BUG_ON(ARRAY_SIZE(npu_cc_debug_mux_parent_names) !=
		     ARRAY_SIZE(npu_cc_debug_mux_sels));
	BUILD_BUG_ON(ARRAY_SIZE(video_cc_debug_mux_parent_names) !=
		     ARRAY_SIZE(video_cc_debug_mux_sels));
	BUILD_BUG_ON(ARRAY_SIZE(cpu_cc_debug_mux_parent_names) !=
		     ARRAY_SIZE(cpu_cc_debug_mux_sels));

	clk = devm_clk_get(&pdev->dev, "xo_clk_src");
	if (IS_ERR(clk)) {
		if (PTR_ERR(clk) != -EPROBE_DEFER)
			dev_err(&pdev->dev, "Unable to get xo clock\n");
		return PTR_ERR(clk);
	}

	debug_mux_priv.cxo = clk;

	for (i = 0; i < ARRAY_SIZE(mux_list); i++) {
		ret = map_debug_bases(pdev, mux_list[i].regmap_name,
				      mux_list[i].mux);
		if (ret)
			return ret;
	}

	for (i = 0; i < ARRAY_SIZE(debugcc_sdmmagpie_hws); i++) {
		clk = devm_clk_register(&pdev->dev, debugcc_sdmmagpie_hws[i]);
		if (IS_ERR(clk)) {
			dev_err(&pdev->dev, "Unable to register %s, err:(%ld)\n",
				clk_hw_get_name(debugcc_sdmmagpie_hws[i]),
				PTR_ERR(clk));
			return PTR_ERR(clk);
		}
	}

	/* Register subordinate CC muxes before the primary GCC mux. */
	for (i = 0; i < ARRAY_SIZE(mux_list) - 1; i++) {
		clk = devm_clk_register(&pdev->dev, &mux_list[i].mux->hw);
		if (IS_ERR(clk)) {
			dev_err(&pdev->dev, "Unable to register %s, err:(%ld)\n",
				clk_hw_get_name(&mux_list[i].mux->hw), PTR_ERR(clk));
			return PTR_ERR(clk);
		}
	}

	clk = devm_clk_register(&pdev->dev, &gcc_debug_mux.hw);
	if (IS_ERR(clk)) {
		dev_err(&pdev->dev, "Unable to register GCC debug mux, err:(%ld)\n",
			PTR_ERR(clk));
		return PTR_ERR(clk);
	}

	ret = clk_debug_measure_register(&gcc_debug_mux.hw);
	if (ret) {
		dev_err(&pdev->dev, "Could not register Measure clock\n");
		return ret;
	}

	dev_info(&pdev->dev, "Registered debug measure clocks\n");
	return 0;
}

static struct platform_driver clk_debug_driver = {
	.probe = clk_debug_sdmmagpie_probe,
	.driver = {
		.name = "debugcc-sdmmagpie",
		.of_match_table = clk_debug_match_table,
	},
};

static int __init clk_debug_sdmmagpie_init(void)
{
	return platform_driver_register(&clk_debug_driver);
}
fs_initcall(clk_debug_sdmmagpie_init);

MODULE_DESCRIPTION("QTI DEBUG CC SDM MAGPIE Driver");
MODULE_LICENSE("GPL v2");
