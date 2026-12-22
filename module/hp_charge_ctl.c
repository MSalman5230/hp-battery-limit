// SPDX-License-Identifier: GPL-2.0
/*
 * hp_charge_ctl - battery charge mode for HP laptops with BIOS WMI command 0x2B
 *
 * DSDT methods: \_SB.WMID.GBCO (read) and SBCO (write).
 * /sys/kernel/hp_charge_ctl/mode : write "auto", "inhibit" or "discharge";
 * reading returns the firmware's answer. Unloading restores "auto".
 */
#include <linux/acpi.h>
#include <linux/dmi.h>
#include <linux/kobject.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/sysfs.h>
#include <linux/wmi.h>

#define HP_BIOS_GUID	"5FB7F034-2C63-45E9-BE91-3D44E2C707E4"
#define HP_SIGNATURE	0x55434553
#define HP_READ		1
#define HP_WRITE	2
#define HP_CHARGE_MODE	0x2B

struct hp_args {
	u32 signature;
	u32 command;
	u32 type;
	u32 size;
	u8 data[4];		/* [0] battery index, [1] mode */
} __packed;

static DEFINE_MUTEX(lock);
static struct kobject *kobj;

static const struct { const char *name; u8 val; } modes[] = {
	{ "auto", 0x00 }, { "discharge", 0x02 }, { "inhibit", 0x05 },
};

/* Returns the firmware return code (0 = ok) or a negative errno. */
static int hp_call(u32 command, u8 mode, u8 out[4])
{
	struct hp_args args = {
		.signature = HP_SIGNATURE, .command = command,
		.type = HP_CHARGE_MODE, .size = 4, .data = { 0, mode, 0, 0 },
	};
	struct acpi_buffer in = { sizeof(args), &args };
	struct acpi_buffer res = { ACPI_ALLOCATE_BUFFER, NULL };
	union acpi_object *obj;
	acpi_status st;
	int ret;

	mutex_lock(&lock);
	/* method id 2 = 4 byte answer, 1 = no answer data */
	st = wmi_evaluate_method(HP_BIOS_GUID, 0, command == HP_READ ? 2 : 1, &in, &res);
	mutex_unlock(&lock);
	if (ACPI_FAILURE(st)) {
		pr_warn("hp_charge_ctl: firmware call failed: %s\n", acpi_format_exception(st));
		return -EIO;
	}
	obj = res.pointer;
	if (!obj || obj->type != ACPI_TYPE_BUFFER || obj->buffer.length < 8) {
		ret = -EINVAL;
	} else {
		ret = ((u32 *)obj->buffer.pointer)[1];
		if (out && obj->buffer.length >= 12)
			memcpy(out, obj->buffer.pointer + 8, 4);
	}
	kfree(obj);
	return ret;
}

static ssize_t mode_show(struct kobject *k, struct kobj_attribute *a, char *buf)
{
	u8 d[4] = { 0xff, 0xff, 0xff, 0xff };
	int rc = hp_call(HP_READ, 0, d);
	const char *n = "unknown";

	if (rc < 0)
		return rc;
	switch (d[0]) {
	case 0x00: n = "auto"; break;
	case 0x01: n = "charging"; break;
	case 0x02: n = "discharge"; break;
	case 0x03: n = "charging-low-current"; break;
	case 0x04: n = "inhibit"; break;
	}
	return sysfs_emit(buf, "%s rc=0x%x data=%4ph\n", n, rc, d);
}

static ssize_t mode_store(struct kobject *k, struct kobj_attribute *a,
			  const char *buf, size_t count)
{
	int i, rc;

	for (i = 0; i < ARRAY_SIZE(modes); i++) {
		if (!sysfs_streq(buf, modes[i].name))
			continue;
		rc = hp_call(HP_WRITE, modes[i].val, NULL);
		if (rc < 0)
			return rc;
		if (rc) {
			pr_warn("hp_charge_ctl: firmware refused %s: 0x%x\n", modes[i].name, rc);
			return -EIO;
		}
		return count;
	}
	return -EINVAL;
}

static struct kobj_attribute mode_attr = __ATTR(mode, 0600, mode_show, mode_store);

/* Only boards where this was tested on real hardware. */
static const struct dmi_system_id boards[] = {
	/* Victus by HP Laptop 16-e0xxx */
	{ .matches = { DMI_MATCH(DMI_BOARD_VENDOR, "HP"),
		       DMI_EXACT_MATCH(DMI_BOARD_NAME, "88EC") } },
	{ }
};
MODULE_DEVICE_TABLE(dmi, boards);

static int __init hp_charge_init(void)
{
	int ret;

	if (!dmi_check_system(boards) || !wmi_has_guid(HP_BIOS_GUID))
		return -ENODEV;
	kobj = kobject_create_and_add("hp_charge_ctl", kernel_kobj);
	if (!kobj)
		return -ENOMEM;
	ret = sysfs_create_file(kobj, &mode_attr.attr);
	if (ret)
		kobject_put(kobj);
	return ret;
}

static void __exit hp_charge_exit(void)
{
	kobject_put(kobj);
	hp_call(HP_WRITE, 0x00, NULL);
}

module_init(hp_charge_init);
module_exit(hp_charge_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("HP laptop battery charge mode (auto, inhibit, discharge)");
