clear; clc; close all;
yalmip('clear');

%% ================== 0) MPC 参数 ==================
Nsim = 24;        % 实际滚动执行时长，单位 h
Np   = 24;        % 每次优化未来 24 h
dt_h = 1;         % 每个时段 1 h

%% ================== 1) 网络与设备参数 ==================
root = 25;
nb = 28;

line = [ ...
    1  2;
    2  3;
    3  4;
    4  5;
    5  6;
    6  7;
    7  8;
    8  9;
    3 10;
    10 11;
    11 12;
    12 13;
    13 14;
    14 15;
    6 16;    
    16 17;
    17 18;
    18 19;
    19 20;
    2 21;
    21 22;
    22 23;
    23 24;
    24 25;
    18 26;
    26 27;
    27 28];

nl = size(line,1);

upstream = zeros(nb,nl);
dnstream = zeros(nb,nl);

for ell = 1:nl
    f = line(ell,1);
    t = line(ell,2);
    dnstream(f,ell) = 1;
    upstream(t,ell) = 1;
end

r_ab = 0.01 * ones(nl,1);
x_ab = 0.01 * ones(nl,1);

V0 = 380;
Vmin = 0 * 380;
Vmax = 5 * 380;

PV_nodes   = [21 26];
WT_nodes   = [1 15];
DG_nodes   = [20 25];
BESS_nodes = [9 28];
H_nodes    = [15 22];
EB_nodes   = 19;

%% ================== 2) 负荷与风光预测基础数据 ==================

base_totalLoad_kW = readmatrix('D:\极地程序\数据pre.xlsx', 'Sheet', '基础数据实测', 'Range', 'E98:E193')'; 

base_WT1_av_kW = readmatrix('D:\极地微电网\202502-202602_every15.xlsx', 'Sheet', 'Sheet1', 'Range', 'D25820:D26107')';
base_WT2_av_kW = readmatrix('D:\极地微电网\202502-202602_every15.xlsx', 'Sheet', 'Sheet1', 'Range', 'D25820:D26107')';

base_PV1_av_kW =readmatrix('D:\极地微电网\202502-202602_every15.xlsx', 'Sheet', 'sheet1', 'Range', 'E25820:E26107')';
base_PV2_av_kW = readmatrix('D:\极地微电网\202502-202602_every15.xlsx', 'Sheet', 'sheet1', 'Range', 'E25820:E26107')';

base_Tout_C = readmatrix('D:\极地程序\数据pre.xlsx', 'Sheet', '基础数据实测', 'Range', 'K2:K357')';

%% ================== 3) 负荷分布与负荷等级 ==================
load_weight = readmatrix('D:\极地程序\数据pre.xlsx', 'Sheet', '基础数据实测', 'Range', 'H2:H29')';
load_weight = max(load_weight(:),0);

CriticalBus = [19 20 23 24 25];
RelBus = [5 6 7 8 9 16 17 18 28];
NonCriticalBus = [1 2 3 4 10 11 12 13 14 15 21 22 26 27];

w_shed = ones(nb,1);
w_shed(CriticalBus) = 1e7;
w_shed(RelBus) = 1e4;
w_shed(NonCriticalBus) = 1e2;

%% ================== 4) 设备参数 ==================
DG_Pmax_kW = 60;
DG_Pmin_kW = 0;
DG_cost = 4.0;

BESS_Pch_max_kW  = 80;
BESS_Pdis_max_kW = 80;
BESS_Emax_kWh = 150;
BESS_Emin_kWh = 20;
BESS1_Emin_kWh = 20;
BESS2_Emin_kWh = 20;
BESS_E0_kWh = 55.40488;

eta_ch = 0.90;
eta_dis = 0.90;
BESS_cost = 0.5;

Pel_max_kW = 30;
Pfc_max_kW = 30;
Hmax_kWh = 1200;
Hmin_kWh = 50;
H0_kWh = 504;

eta_el = 0.70;
eta_fc = 0.65;
H2_fc_cost = 1;
H2_el_cost = 1;

Tin0_C = 22;
Tmin_C = 20;
Tmax_C = 26;

EB_Pmax_kW = 120;
eta_EB = 0.95;
gamma_DG_heat = 0.45;

a_T = 0.96;
b_T = 0.02;
TempSlackCost = 1e5;

PitchCost = 0.01;

%% ================== 5) 当前状态初始化 ==================
E_now = zeros(nb,1);
E_now(9)  = BESS_E0_kWh;
E_now(28) = BESS_E0_kWh;

H_now = zeros(nb,1);
H_now(15) = H0_kWh;
H_now(22) = H0_kWh;

Tin_now = Tin0_C;

%% ================== 6) 结果记录 ==================
rec_Load_total = zeros(1,Nsim);
rec_Served_total = zeros(1,Nsim);
rec_Shed_total = zeros(1,Nsim);
rec_Shed_rate = zeros(1,Nsim);

rec_Served_critical = zeros(1,Nsim);
rec_Served_rel = zeros(1,Nsim);
rec_Served_non = zeros(1,Nsim);

rec_P_wt = zeros(1,Nsim);
rec_P_pv = zeros(1,Nsim);
rec_P_dg = zeros(1,Nsim);
rec_P_fc = zeros(1,Nsim);
rec_P_dis = zeros(1,Nsim);
rec_P_ch = zeros(1,Nsim);
rec_P_el = zeros(1,Nsim);
rec_P_EB = zeros(1,Nsim);

rec_E9 = zeros(1,Nsim+1);
rec_E28 = zeros(1,Nsim+1);
rec_H15 = zeros(1,Nsim+1);
rec_H22 = zeros(1,Nsim+1);
rec_Tin = zeros(1,Nsim+1);

rec_E9(1) = E_now(9);
rec_E28(1) = E_now(28);
rec_H15(1) = H_now(15);
rec_H22(1) = H_now(22);
rec_Tin(1) = Tin_now;

lastPlan = [];

opt = sdpsettings('solver','gurobi','verbose',0);

fprintf('\n====================================================\n');
fprintf('开始 MPC 滚动调度：每 1 h 优化未来 24 h，只执行第 1 h\n');
fprintf('====================================================\n');

%% ================== 7) MPC 滚动优化主循环 ==================
for k = 1:Nsim

    fprintf('\n========== MPC 滚动时刻 k = %d h，优化未来 %d h ==========\n', k, Np);

    yalmip('clear');

    idx = k : k + Np - 1;

    totalLoad_kW = base_totalLoad_kW(idx);
    WT1_av_kW = base_WT1_av_kW(idx);
    WT2_av_kW = base_WT2_av_kW(idx);
    PV1_av_kW = base_PV1_av_kW(idx);
    PV2_av_kW = base_PV2_av_kW(idx);
    Tout_C = base_Tout_C(idx);

    [sol, out] = solve_mpc_24h( ...
        Np, dt_h, nb, nl, root, line, upstream, dnstream, ...
        r_ab, x_ab, V0, Vmin, Vmax, ...
        PV_nodes, WT_nodes, DG_nodes, BESS_nodes, H_nodes, EB_nodes, ...
        totalLoad_kW, load_weight, ...
        WT1_av_kW, WT2_av_kW, PV1_av_kW, PV2_av_kW, Tout_C, ...
        CriticalBus, RelBus, NonCriticalBus, w_shed, ...
        DG_Pmax_kW, DG_Pmin_kW, DG_cost, ...
        BESS_Pch_max_kW, BESS_Pdis_max_kW, BESS_Emax_kWh, BESS_Emin_kWh, ...
        BESS1_Emin_kWh, BESS2_Emin_kWh, eta_ch, eta_dis, BESS_cost, ...
        Pel_max_kW, Pfc_max_kW, Hmax_kWh, Hmin_kWh, eta_el, eta_fc, H2_fc_cost, H2_el_cost, ...
        EB_Pmax_kW, eta_EB, gamma_DG_heat, ...
        Tin_now, Tmin_C, Tmax_C, a_T, b_T, TempSlackCost, PitchCost, ...
        E_now, H_now, opt);

    if sol.problem ~= 0
        fprintf('MPC 在 k = %d h 求解失败：%s\n', k, sol.info);
        break;
    end

    fprintf('MPC 在 k = %d h 求解成功。\n', k);

    %% ---------- 只执行第 1 h ----------
    Pd_kW_v = out.Pd_kW;
    Pd_serv_v = out.Pd_serv;
    Shed_v = max(Pd_kW_v - Pd_serv_v, 0);

    P_wt_v = out.P_wt;
    P_pv_v = out.P_pv;
    P_dg_v = out.P_dg;
    P_ch_v = out.P_ch;
    P_dis_v = out.P_dis;
    E_bess_v = out.E_bess;
    Pel_v = out.Pel;
    Pfc_v = out.Pfc;
    H_v = out.H;
    P_EB_v = out.P_EB;
    Tin_v = out.Tin;

    load_total_1h = sum(Pd_kW_v(:,1)) * dt_h;
    served_total_1h = sum(Pd_serv_v(:,1)) * dt_h;
    shed_total_1h = sum(Shed_v(:,1)) * dt_h;

    rec_Load_total(k) = load_total_1h;
    rec_Served_total(k) = served_total_1h;
    rec_Shed_total(k) = shed_total_1h;
    rec_Shed_rate(k) = 100 * shed_total_1h / max(load_total_1h,1e-9);

    rec_Served_critical(k) = sum(Pd_serv_v(CriticalBus,1)) * dt_h;
    rec_Served_rel(k) = sum(Pd_serv_v(RelBus,1)) * dt_h;
    rec_Served_non(k) = sum(Pd_serv_v(NonCriticalBus,1)) * dt_h;

    rec_P_wt(k) = sum(P_wt_v(:,1));
    rec_P_pv(k) = sum(P_pv_v(:,1));
    rec_P_dg(k) = sum(P_dg_v(:,1));
    rec_P_fc(k) = sum(Pfc_v(:,1));
    rec_P_dis(k) = sum(P_dis_v(:,1));
    rec_P_ch(k) = sum(P_ch_v(:,1));
    rec_P_el(k) = sum(Pel_v(:,1));
    rec_P_EB(k) = sum(P_EB_v(:,1));

    %% ---------- 更新下一轮初始状态 ----------
    E_now(9)  = E_bess_v(9,2);
    E_now(28) = E_bess_v(28,2);

    H_now(15) = H_v(15,2);
    H_now(22) = H_v(22,2);

    Tin_now = Tin_v(2);

    rec_E9(k+1) = E_now(9);
    rec_E28(k+1) = E_now(28);
    rec_H15(k+1) = H_now(15);
    rec_H22(k+1) = H_now(22);
    rec_Tin(k+1) = Tin_now;

    %% ---------- 保存当前滚动时刻对应的未来 24 h 计划 ----------
    lastPlan = out;
    lastPlan.k = k;
    lastPlan.t_plan = k : k + Np - 1;
    lastPlan.t_state = k-1 : k + Np - 1;

    fprintf(['执行第 1 h：总负荷 = %.2f kWh，供电 = %.2f kWh，切负荷 = %.2f kWh，' ...
             'E9 = %.2f，E28 = %.2f，H15 = %.2f，H22 = %.2f，Tin = %.2f\n'], ...
             load_total_1h, served_total_1h, shed_total_1h, ...
             E_now(9), E_now(28), H_now(15), H_now(22), Tin_now);

end

Tend = k;

%% ================== 8) 输出 MPC 统计结果 ==================
fprintf('\n================ MPC 滚动调度结果 ================\n');
fprintf('实际滚动执行时长 = %d h\n', Tend);
fprintf('每次优化未来窗口 = %d h\n', Np);

fprintf('累计总负荷 = %.2f kWh\n', sum(rec_Load_total(1:Tend)));
fprintf('累计供电量 = %.2f kWh\n', sum(rec_Served_total(1:Tend)));
fprintf('累计切负荷 = %.2f kWh\n', sum(rec_Shed_total(1:Tend)));

fprintf('累计切负荷率 = %.2f %%\n', ...
    100 * sum(rec_Shed_total(1:Tend)) / max(sum(rec_Load_total(1:Tend)),1e-9));

fprintf('末端 E9  = %.2f kWh\n', rec_E9(Tend+1));
fprintf('末端 E28 = %.2f kWh\n', rec_E28(Tend+1));
fprintf('末端 H15 = %.2f kWh\n', rec_H15(Tend+1));
fprintf('末端 H22 = %.2f kWh\n', rec_H22(Tend+1));
fprintf('末端 Tin = %.2f degC\n', rec_Tin(Tend+1));
fprintf('==================================================\n');
%% ========================================================================
%                         局部函数：单次 24 h MPC 优化
% ========================================================================
function [sol, out] = solve_mpc_24h( ...
    T, dt_h, nb, nl, root, line, upstream, dnstream, ...
    r_ab, x_ab, V0, Vmin, Vmax, ...
    PV_nodes, WT_nodes, DG_nodes, BESS_nodes, H_nodes, EB_nodes, ...
    totalLoad_kW, load_weight, ...
    WT1_av_kW, WT2_av_kW, PV1_av_kW, PV2_av_kW, Tout_C, ...
    CriticalBus, RelBus, NonCriticalBus, w_shed, ...
    DG_Pmax_kW, DG_Pmin_kW, DG_cost, ...
    BESS_Pch_max_kW, BESS_Pdis_max_kW, BESS_Emax_kWh, BESS_Emin_kWh, ...
    BESS1_Emin_kWh, BESS2_Emin_kWh, eta_ch, eta_dis, BESS_cost, ...
    Pel_max_kW, Pfc_max_kW, Hmax_kWh, Hmin_kWh, eta_el, eta_fc, H2_fc_cost, H2_el_cost, ...
    EB_Pmax_kW, eta_EB, gamma_DG_heat, ...
    Tin_now, Tmin_C, Tmax_C, a_T, b_T, TempSlackCost, PitchCost, ...
    E_now, H_now, opt)

    %% ---------- 1) 当前 24 h 负荷矩阵 ----------
    totalLoad_kW = totalLoad_kW(:).';
    WT1_av_kW = WT1_av_kW(:).';
    WT2_av_kW = WT2_av_kW(:).';
    PV1_av_kW = PV1_av_kW(:).';
    PV2_av_kW = PV2_av_kW(:).';
    Tout_C = Tout_C(:).';

    Pd_kW = (load_weight(:) / sum(load_weight(:))) * totalLoad_kW;

    P_ab_max = 600 * ones(nl,T);
    Q_ab_max = 600 * ones(nl,T);

    %% ---------- 2) 决策变量 ----------
    P_ab = sdpvar(nl,T,'full');
    Q_ab = sdpvar(nl,T,'full');
    V_n  = sdpvar(nb,T,'full');

    P_n = sdpvar(nb,T,'full');
    Q_n = sdpvar(nb,T,'full');

    Pd_serv = sdpvar(nb,T,'full');

    beta = sdpvar(nb,T,'full');
    P_wt = sdpvar(nb,T,'full');

    P_pv = sdpvar(nb,T,'full');

    P_dg = sdpvar(nb,T,'full');
    Q_dg = sdpvar(nb,T,'full');

    P_ch  = sdpvar(nb,T,'full');
    P_dis = sdpvar(nb,T,'full');
    E_bess = sdpvar(nb,T+1,'full');
    u_ch = binvar(nb,T,'full');
    u_dis = binvar(nb,T,'full');

    Pel = sdpvar(nb,T,'full');
    Pfc = sdpvar(nb,T,'full');
    H = sdpvar(nb,T+1,'full');
    u_el = binvar(nb,T,'full');
    u_fc = binvar(nb,T,'full');

    P_EB = sdpvar(nb,T,'full');

    Tin = sdpvar(1,T+1,'full');
    T_under = sdpvar(1,T,'full');
    T_over  = sdpvar(1,T,'full');

    %% ---------- 3) 约束 ----------
    Cons = [];

    % 电压降
    for ell = 1:nl
        a = line(ell,1);
        b = line(ell,2);
        Cons = [Cons, V_n(a,:) - V_n(b,:) == ...
            (r_ab(ell)*P_ab(ell,:) + x_ab(ell)*Q_ab(ell,:)) / V0];
    end

    Cons = [Cons, P_ab >= -P_ab_max, P_ab <= P_ab_max];
    Cons = [Cons, Q_ab >= -Q_ab_max, Q_ab <= Q_ab_max];
    Cons = [Cons, V_n >= Vmin, V_n <= Vmax];
    Cons = [Cons, V_n(root,:) == V0];

    % 负荷供电
    Cons = [Cons, Pd_serv >= 0, Pd_serv <= Pd_kW];

    % 关键负荷全供
    Cons = [Cons, Pd_serv(CriticalBus,:) == Pd_kW(CriticalBus,:)];

    % 相对关键负荷至少供 50%
    Cons = [Cons, Pd_serv(RelBus,:) >= 0.5 * Pd_kW(RelBus,:)];

    % 非关键负荷允许全部切除，不额外加下界

    % 风机
    Cons = [Cons, beta(WT_nodes,:) >= 5, beta(WT_nodes,:) <= 45];
    Cons = [Cons, beta(setdiff(1:nb,WT_nodes),:) == 0];

    Cons = [Cons, P_wt(1,:) >= 0];
    Cons = [Cons, P_wt(1,:) <= WT1_av_kW .* ((45 - beta(1,:)) / 40)];

    Cons = [Cons, P_wt(15,:) >= 0];
    Cons = [Cons, P_wt(15,:) <= WT2_av_kW .* ((45 - beta(15,:)) / 40)];

    Cons = [Cons, P_wt(setdiff(1:nb,WT_nodes),:) == 0];

    % 光伏
    Cons = [Cons, P_pv(21,:) >= 0, P_pv(21,:) <= PV1_av_kW];
    Cons = [Cons, P_pv(26,:) >= 0, P_pv(26,:) <= PV2_av_kW];
    Cons = [Cons, P_pv(setdiff(1:nb,PV_nodes),:) == 0];

    % 柴发
    Cons = [Cons, P_dg(DG_nodes,:) >= DG_Pmin_kW];
    Cons = [Cons, P_dg(DG_nodes,:) <= DG_Pmax_kW];
    Cons = [Cons, P_dg(setdiff(1:nb,DG_nodes),:) == 0];

    Cons = [Cons, Q_dg(DG_nodes,:) >= -1000, Q_dg(DG_nodes,:) <= 1000];
    Cons = [Cons, Q_dg(setdiff(1:nb,DG_nodes),:) == 0];

    % 储能
    Cons = [Cons, P_ch(setdiff(1:nb,BESS_nodes),:) == 0];
    Cons = [Cons, P_dis(setdiff(1:nb,BESS_nodes),:) == 0];
    Cons = [Cons, E_bess(setdiff(1:nb,BESS_nodes),:) == 0];
    Cons = [Cons, u_ch(setdiff(1:nb,BESS_nodes),:) == 0];
    Cons = [Cons, u_dis(setdiff(1:nb,BESS_nodes),:) == 0];

    for jj = 1:length(BESS_nodes)
        n = BESS_nodes(jj);

        Cons = [Cons, P_ch(n,:) >= 0];
        Cons = [Cons, P_ch(n,:) <= BESS_Pch_max_kW * u_ch(n,:)];

        Cons = [Cons, P_dis(n,:) >= 0];
        Cons = [Cons, P_dis(n,:) <= BESS_Pdis_max_kW * u_dis(n,:)];

        Cons = [Cons, u_ch(n,:) + u_dis(n,:) <= 1];

        Cons = [Cons, E_bess(n,:) >= BESS_Emin_kWh];
        Cons = [Cons, E_bess(n,:) <= BESS_Emax_kWh];
    end

    Cons = [Cons, E_bess(9,1) == E_now(9)];
    Cons = [Cons, E_bess(28,1) == E_now(28)];

    Cons = [Cons, E_bess(9,T) >= BESS1_Emin_kWh];
    Cons = [Cons, E_bess(28,T) >= BESS2_Emin_kWh];
    Cons = [Cons, E_bess(9,T+1) >= BESS1_Emin_kWh];
    Cons = [Cons, E_bess(28,T+1) >= BESS2_Emin_kWh];

    for t = 1:T
        Cons = [Cons, E_bess(BESS_nodes,t+1) == ...
            E_bess(BESS_nodes,t) ...
            + eta_ch * P_ch(BESS_nodes,t) * dt_h ...
            - (1/eta_dis) * P_dis(BESS_nodes,t) * dt_h];
    end

    % 氢系统
    Cons = [Cons, Pel(setdiff(1:nb,H_nodes),:) == 0];
    Cons = [Cons, Pfc(setdiff(1:nb,H_nodes),:) == 0];
    Cons = [Cons, H(setdiff(1:nb,H_nodes),:) == 0];
    Cons = [Cons, u_el(setdiff(1:nb,H_nodes),:) == 0];
    Cons = [Cons, u_fc(setdiff(1:nb,H_nodes),:) == 0];

    for jj = 1:length(H_nodes)
        n = H_nodes(jj);

        Cons = [Cons, Pel(n,:) >= 0];
        Cons = [Cons, Pel(n,:) <= Pel_max_kW * u_el(n,:)];

        Cons = [Cons, Pfc(n,:) >= 0];
        Cons = [Cons, Pfc(n,:) <= Pfc_max_kW * u_fc(n,:)];

        Cons = [Cons, u_el(n,:) + u_fc(n,:) <= 1];

        Cons = [Cons, H(n,:) >= Hmin_kWh];
        Cons = [Cons, H(n,:) <= Hmax_kWh];
    end

    Cons = [Cons, H(15,1) == H_now(15)];
    Cons = [Cons, H(22,1) == H_now(22)];

    Cons = [Cons, H(15,T) >= 60];
    Cons = [Cons, H(22,T) >= 70];
    Cons = [Cons, H(15,T+1) >= 60];
    Cons = [Cons, H(22,T+1) >= 70];

    for t = 1:T
        Cons = [Cons, H(H_nodes,t+1) == ...
            H(H_nodes,t) ...
            + eta_el * Pel(H_nodes,t) * dt_h ...
            - (1/eta_fc) * Pfc(H_nodes,t) * dt_h];
    end

    % 电锅炉
    Cons = [Cons, P_EB(setdiff(1:nb,EB_nodes),:) == 0];
    Cons = [Cons, P_EB(EB_nodes,:) >= 0];
    Cons = [Cons, P_EB(EB_nodes,:) <= EB_Pmax_kW];

    % 室温
    Cons = [Cons, Tin(1) == Tin_now];
    Cons = [Cons, T_under >= 0, T_over >= 0];

    for t = 1:T
        Q_EB_kWth = eta_EB * P_EB(19,t);
        Q_DG_kWth = gamma_DG_heat * sum(P_dg(:,t));
        Q_heat_kWth = Q_EB_kWth + Q_DG_kWth;

        Cons = [Cons, Tin(t+1) == ...
            a_T * Tin(t) + (1-a_T) * Tout_C(t) + b_T * Q_heat_kWth];

        Cons = [Cons, Tin(t) >= Tmin_C - T_under(t)];
        Cons = [Cons, Tin(t) <= Tmax_C + T_over(t)];
    end

    Cons = [Cons, Tin(T+1) >= Tmin_C];
    Cons = [Cons, Tin(T+1) <= Tmax_C];

    % 潮流功率平衡
    Cons = [Cons, P_n == -upstream * P_ab + dnstream * P_ab];
    Cons = [Cons, Q_n == -upstream * Q_ab + dnstream * Q_ab];

    Cons = [Cons, ...
        P_n ...
        + Pd_serv ...
        + P_EB ...
        - P_dg ...
        - P_pv ...
        - P_wt ...
        - P_dis ...
        + P_ch ...
        - Pfc ...
        + Pel == 0];

    Cons = [Cons, Q_n + 0.484 * Pd_serv - Q_dg == 0];

    %% ---------- 4) 目标函数 ----------
    Shed_kW = Pd_kW - Pd_serv;

    W_shed_mat = repmat(w_shed,1,T);

    Obj_shed = dt_h * sum(sum(W_shed_mat .* Shed_kW));
    Obj_dg = DG_cost * dt_h * sum(P_dg(:));
    Obj_bess = BESS_cost * dt_h * sum(P_ch(:) + P_dis(:));
    Obj_h2 = H2_fc_cost * dt_h * sum(Pfc(:)) + H2_el_cost * dt_h * sum(Pel(:));
    Obj_temp = TempSlackCost * sum(T_under + T_over);
    Obj_pitch = PitchCost * sum(sum(beta(WT_nodes,:)));

    Objective = Obj_shed + Obj_dg + Obj_bess + Obj_h2 + Obj_temp + Obj_pitch;

    %% ---------- 5) 求解 ----------
    sol = optimize(Cons, Objective, opt);

    %% ---------- 6) 输出 ----------
    out = struct();

    if sol.problem == 0
        out.Pd_kW = Pd_kW;
        out.Pd_serv = value(Pd_serv);

        out.P_wt = value(P_wt);
        out.beta = value(beta);
        out.P_pv = value(P_pv);

        out.P_dg = value(P_dg);
        out.Q_dg = value(Q_dg);

        out.P_ch = value(P_ch);
        out.P_dis = value(P_dis);
        out.E_bess = value(E_bess);

        out.Pel = value(Pel);
        out.Pfc = value(Pfc);
        out.H = value(H);

        out.P_EB = value(P_EB);
        out.Tin = value(Tin);
    end

end